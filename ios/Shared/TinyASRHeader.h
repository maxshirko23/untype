#ifndef TINYASR_HEADER_H
#define TINYASR_HEADER_H

#include <stddef.h>
#include <stdint.h>

void* tinyasr_load_file(const char* asr_path, const char* vad_path, char* err, size_t err_len);
int32_t tinyasr_set_para_file(void* models, const char* para_path, char* err, size_t err_len);
void tinyasr_set_threads(void* models, uint32_t threads);
void tinyasr_free(void* models);

void* tinyasr_file_new(void* models, const char* lang, uint32_t beam, char* err, size_t err_len);
void tinyasr_file_set_context(void* file, const char* hotwords, const char* b, const char* c, float score);
void tinyasr_file_push(void* file, const float* pcm, size_t count);
void tinyasr_file_finish(void* file);
const char* tinyasr_file_next(void* file);
void tinyasr_file_free(void* file);

void* tinylid_load(const uint8_t* data, size_t len);
void tinylid_set_threads(void* lid, uint32_t threads);
int32_t tinylid_set_vad(void* lid, const uint8_t* data, size_t len);
int32_t tinylid_detect(void* lid, const float* pcm, size_t count, const char* candidates, char* out_lang, size_t out_len, float* out_prob);
void tinylid_free(void* lid);

#endif
