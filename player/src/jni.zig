const std = @import("std");

const jni = @import("jni");
const player_root = @import("player_root");

const android_log = struct {
    extern "log" fn __android_log_write(prio: c_int, tag: [*:0]const u8, text: [*:0]const u8) c_int;

    const PRIO_DEBUG: c_int = 3;
    const PRIO_INFO: c_int = 4;
    const PRIO_WARN: c_int = 5;
    const PRIO_ERROR: c_int = 6;

    fn logFn(
        comptime level: std.log.Level,
        comptime scope: @EnumLiteral(),
        comptime format: []const u8,
        args: anytype,
    ) void {
        const prio: c_int = switch (level) {
            .err => PRIO_ERROR,
            .warn => PRIO_WARN,
            .info => PRIO_INFO,
            .debug => PRIO_DEBUG,
        };

        const prefix = if (scope == .default) "" else "(" ++ @tagName(scope) ++ ") ";

        var buffer: [512]u8 = undefined;
        const msg = std.fmt.bufPrintZ(&buffer, prefix ++ format, args) catch return;

        _ = __android_log_write(prio, "MelodinkPlayer", msg);
    }
};

pub const std_options: std.Options = .{
    .logFn = android_log.logFn,
};

const jni_class_path = "ink/melod/app/MelodinkPlayer";

const CallbackBridge = struct {
    var vm: ?[*c]jni.JavaVM = null;
    var class_ref: jni.jclass = null;
    var method: jni.jmethodID = null;

    fn init(vm_ptr: [*c]jni.JavaVM, env: [*c]jni.JNIEnv) void {
        vm = vm_ptr;

        const local_class = env.*.*.FindClass.?(env, jni_class_path) orelse {
            std.log.err("JNI_OnLoad: FindClass({s}) failed", .{jni_class_path});
            return;
        };
        defer env.*.*.DeleteLocalRef.?(env, local_class);

        class_ref = env.*.*.NewGlobalRef.?(env, local_class);

        method = env.*.*.GetStaticMethodID.?(env, class_ref, "nativeOnEvent", "(Ljava/lang/String;)V");
    }

    fn onEvent(json: [*c]const u8) callconv(.c) void {
        const the_vm = vm orelse return;
        const method_id = method orelse return;

        var env: [*c]jni.JNIEnv = null;
        const already_attached = the_vm.*.*.GetEnv.?(the_vm, @ptrCast(&env), jni.JNI_VERSION_1_6) == 0;

        if (!already_attached) {
            if (the_vm.*.*.AttachCurrentThread.?(the_vm, @ptrCast(&env), null) != 0) {
                std.log.warn("CallbackBridge: AttachCurrentThread failed", .{});
                return;
            }
        }
        defer if (!already_attached) {
            _ = the_vm.*.*.DetachCurrentThread.?(the_vm);
        };

        const jstr = env.*.*.NewStringUTF.?(env, json);
        defer env.*.*.DeleteLocalRef.?(env, jstr);

        var args = [_]jni.jvalue{.{ .l = jstr }};
        env.*.*.CallStaticVoidMethodA.?(env, class_ref, method_id, &args);
    }
};

pub export fn JNI_OnLoad(vm: [*c]jni.JavaVM, reserved: ?*anyopaque) callconv(.c) jni.jint {
    _ = reserved;

    var env: [*c]jni.JNIEnv = null;
    if (vm.*.*.GetEnv.?(vm, @ptrCast(&env), jni.JNI_VERSION_1_6) != 0) {
        std.log.err("JNI_OnLoad: GetEnv failed", .{});
        return jni.JNI_VERSION_1_6;
    }

    CallbackBridge.init(vm, env);

    return jni.JNI_VERSION_1_6;
}

pub export fn Java_ink_melod_app_MelodinkPlayer_miPlayerInit(env: [*c]jni.JNIEnv, this: jni.jobject) callconv(.c) void {
    _ = env;
    _ = this;

    player_root.mi_player_init();
    player_root.mi_player_register_event_callback(&CallbackBridge.onEvent);
}

pub export fn Java_ink_melod_app_MelodinkPlayer_miPlayerFree(env: [*c]jni.JNIEnv, this: jni.jobject) callconv(.c) void {
    _ = env;
    _ = this;

    player_root.mi_player_free();
}

pub export fn Java_ink_melod_app_MelodinkPlayer_miPlayerCommand(env: [*c]jni.JNIEnv, this: jni.jobject, request: jni.jstring) callconv(.c) jni.jstring {
    _ = this;

    const req = env.*.*.GetStringUTFChars.?(env, request, null);
    defer env.*.*.ReleaseStringUTFChars.?(env, request, req);

    const response = player_root.mi_player_command(req);
    if (response == null) return null;
    defer player_root.mi_player_free_response(response);

    return env.*.*.NewStringUTF.?(env, response);
}
