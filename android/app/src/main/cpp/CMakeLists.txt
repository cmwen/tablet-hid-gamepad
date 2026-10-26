cmake_minimum_required(VERSION 3.22.1)
project(gamepad_usb_hid LANGUAGES C)
add_library(gamepad_usb_hid SHARED usb_functionfs_hid.c)
target_compile_features(gamepad_usb_hid PRIVATE c_std_11)
target_compile_options(gamepad_usb_hid PRIVATE -Wall -Wextra -Werror)

# Current upstream supplies an Android static archive; unsupported ABIs retain
# the manual/rule UI and report native AI unavailable.
if(ANDROID_ABI STREQUAL "arm64-v8a")
  enable_language(CXX)
  add_library(needle_upstream STATIC IMPORTED)
  set_target_properties(needle_upstream PROPERTIES IMPORTED_LOCATION
    "${CMAKE_CURRENT_SOURCE_DIR}/needle/arm64-v8a/libneedle.a")
  add_library(gamepad_needle SHARED needle_anchor.c)
  set_target_properties(gamepad_needle PROPERTIES LINKER_LANGUAGE CXX)
  target_link_libraries(gamepad_needle PRIVATE
    -Wl,--whole-archive needle_upstream -Wl,--no-whole-archive log android m)
  target_link_options(gamepad_needle PRIVATE "-Wl,-z,max-page-size=16384")
  add_library(gamepad_ai SHARED needle_bridge.c)
  target_link_libraries(gamepad_ai PRIVATE dl)
  target_link_options(gamepad_ai PRIVATE "-Wl,-z,max-page-size=16384")
endif()
