#ifndef MI_PLAYER_H
#define MI_PLAYER_H

#ifdef __cplusplus
extern "C" {
#endif

void mi_player_init(void);

void mi_player_free(void);

const char *_Nullable mi_player_command(const char *_Nonnull req);

void mi_player_free_response(const char *_Nullable str);

void mi_player_register_event_callback(void (*_Nonnull callback)(const char *_Nonnull json));

#ifdef __cplusplus
}
#endif

#endif // MI_PLAYER_H
