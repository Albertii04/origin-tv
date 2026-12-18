int sb_stream_is_limit(const Stream *s) {
  const char *f[] = { s->name, s->title, s->filename };
  for (int i = 0; i < 3; i++)
    if (ci_has(f[i], "rate-limit") || ci_has(f[i], "rate limit") || ci_has(f[i], "too many requests"))
      return 1;
  return 0;
}
