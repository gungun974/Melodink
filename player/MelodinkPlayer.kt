package ink.melod.app

object MelodinkPlayer {
    init {
        System.loadLibrary("melodink_player")
    }

    var onEvent: ((String) -> Unit)? = null

    @JvmStatic
    fun nativeOnEvent(json: String) {
        onEvent?.invoke(json)
    }

    external fun miPlayerInit()

    external fun miPlayerFree()

    external fun miPlayerCommand(request: String): String?
}
