#pragma once
#include "rust/cxx.h"

int launch(rust::Str options);
rust::Vec<rust::String> mime_info(rust::Str path);
rust::Vec<int32_t> dimensions(rust::Str path);
void send_partial(rust::Str result);
bool is_cancelled();
