#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* This helper owns the dlopen reference. Closing it destroys upstream globals,
 * allowing an idle worker to release both loaded models. Serialize all calls. */
static void* engine;
static unsigned char* weights[2];
static char error[512];
const char* gamepad_ai_error(void) { return error; }
int gamepad_ai_open(void) {
  if (engine) return 0;
  engine = dlopen("libgamepad_needle.so", RTLD_NOW | RTLD_LOCAL);
  if (!engine) { snprintf(error, sizeof(error), "%s", dlerror()); return -1; }
  const char* required[] = {"needle_load", "needle_init", "needle_complete",
    "needle_reset", "needle_transcribe", "needle_last_error"};
  for (unsigned i = 0; i < sizeof(required) / sizeof(required[0]); i++) {
    if (!dlsym(engine, required[i])) {
      snprintf(error, sizeof(error), "Missing upstream ABI symbol: %s", required[i]);
      dlclose(engine); engine = NULL; return -1;
    }
  }
  return 0;
}
void gamepad_ai_close(void) {
  if (engine) dlclose(engine);
  engine = NULL;
  free(weights[0]); free(weights[1]); weights[0] = weights[1] = NULL;
}
static int checked(int code) {
  if (code < 0 && engine) {
    const char* (*last)(void) = dlsym(engine, "needle_last_error");
    snprintf(error, sizeof(error), "%s", last ? last() : "Native inference failed");
  }
  return code;
}
int gamepad_ai_load(const unsigned char* bytes, uint64_t length, int kind) {
  if (kind < 0 || kind > 1 || gamepad_ai_open() < 0) return -1;
  unsigned char* retained = malloc(length);
  if (!retained) return -1;
  memcpy(retained, bytes, length);
  int (*load)(const unsigned char*, unsigned long long) = dlsym(engine, "needle_load");
  int result = checked(load(retained, length));
  if (result < 0) free(retained);
  else { free(weights[kind]); weights[kind] = retained; }
  return result;
}
int gamepad_ai_text(const char* tools, const char* input, char* out, int capacity) {
  if (!engine) return -1;
  int (*init)(const char*,const char*,const char*) = dlsym(engine,"needle_init");
  int (*complete)(const char*,const float*,int,int,char*,int) = dlsym(engine,"needle_complete");
  void (*reset)(void) = dlsym(engine,"needle_reset");
  reset();
  int result = checked(init("Interpret only the provided application settings tools. Do not invent missing values.", tools, NULL));
  if (result < 0) return result;
  return checked(complete(input, NULL, 0, 256, out, capacity));
}
int gamepad_ai_audio(const float* pcm,int count,char* out,int capacity) {
  if (!engine) return -1;
  int (*transcribe)(const float*,int,const char*,const char*,int,char*,int) = dlsym(engine,"needle_transcribe");
  return checked(transcribe(pcm,count,NULL,NULL,0,out,capacity));
}
