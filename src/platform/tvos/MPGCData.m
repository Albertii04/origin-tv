// Public catalogue metadata, free-to-air sources and guide data. No user tokens here.
#import "MPGCData.h"
#import <zlib.h>

static NSString *str(id value) { return [value isKindOfClass:NSString.class] ? value : @""; }
static NSString *clean(NSString *s) {
  return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
static NSString *attr(NSString *line, NSString *name) {
  NSString *prefix = [name stringByAppendingString:@"=\""];
  NSRange range = [line rangeOfString:prefix];
  if (range.location == NSNotFound)
    return @"";
  NSString *tail = [line substringFromIndex:NSMaxRange(range)];
  return [tail componentsSeparatedByString:@"\""].firstObject;
}
static NSData *expanded(NSData *input) {
  if (!input.length || input.length > 16 * 1024 * 1024)
    return nil;
  const unsigned char *p = input.bytes;
  if (input.length < 2 || p[0] != 31 || p[1] != 139)
    return input;
  z_stream z = {0};
  z.avail_in = (uInt)input.length;
  z.next_in = (Bytef *)p;
  if (inflateInit2(&z, 31) != Z_OK)
    return nil;
  NSMutableData *out = [NSMutableData data];
  int rc = Z_OK;
  while (rc == Z_OK && out.length < 32 * 1024 * 1024) {
    unsigned char buf[32768];
    z.avail_out = sizeof buf;
    z.next_out = buf;
    rc = inflate(&z, Z_NO_FLUSH);
    [out appendBytes:buf length:sizeof(buf) - z.avail_out];
  }
  inflateEnd(&z);
  return rc == Z_STREAM_END ? out : nil;
}
@implementation MPGCGuide {
  NSDate *_date;
  NSDateFormatter *_clock;
  NSString *_channel;
  NSDate *_start, *_stop;
  NSMutableString *_title;
  BOOL _inside;
}
+ (NSArray *)channelsFromM3U:(NSString *)list {
  NSMutableDictionary *lookup = [NSMutableDictionary dictionary];
  NSMutableArray *out = [NSMutableArray array];
  NSString *info = nil;
  for (NSString *raw in [list componentsSeparatedByString:@"\n"]) {
    NSString *line = clean(raw);
    if ([line hasPrefix:@"#EXTINF:"]) {
      info = line;
      continue;
    }
    if (!info || !line.length || [line hasPrefix:@"#"])
      continue;
    NSString *ident = attr(info, @"tvg-id"), *group = attr(info, @"group-title");
    NSString *name = attr(info, @"tvg-name");
    if (!name.length)
      name = [info componentsSeparatedByString:@","].lastObject;
    if (!ident.length)
      ident = name;
    info = nil;
    if (![line hasPrefix:@"https://"] || ![line.lowercaseString containsString:@"m3u8"] || [line containsString:@"["] ||
        !ident.length || !name.length)
      continue;
    NSURL *url = [NSURL URLWithString:line];
    if (!url.host.length || url.user || url.password)
      continue;
    NSMutableArray *sources = lookup[ident];
    if (!sources) {
      sources = [NSMutableArray array];
      lookup[ident] = sources;
      [out addObject:@{@"id" : ident, @"name" : name, @"group" : group, @"type" : @"tv", @"sources" : sources}];
    }
    if (![sources containsObject:url])
      [sources addObject:url];
  }
  return out;
}
+ (instancetype)guide:(NSData *)xml at:(NSDate *)date {
  MPGCGuide *guide = [MPGCGuide new];
  guide.schedule = [NSMutableDictionary dictionary];
  guide->_date = date;
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  fmt.dateFormat = @"yyyyMMddHHmmss Z";
  guide->_clock = fmt;
  NSData *data = expanded(xml);
  if (data.length) {
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.shouldResolveExternalEntities = NO;
    parser.delegate = guide;
    if (![parser parse])
      [guide.schedule removeAllObjects];
  }
  return guide;
}
- (void)parser:(NSXMLParser *)p
    didStartElement:(NSString *)el
       namespaceURI:(NSString *)ns
      qualifiedName:(NSString *)q
         attributes:(NSDictionary *)attrs {
  if ([el isEqual:@"programme"] && attrs[@"start"] && attrs[@"stop"]) {
    _channel = attrs[@"channel"];
    _start = [_clock dateFromString:attrs[@"start"] ?: @""];
    _stop = [_clock dateFromString:attrs[@"stop"] ?: @""];
    _title = nil;
  }
  if ([el isEqual:@"title"] && _channel.length && !_title) {
    _inside = YES;
    _title = [NSMutableString string];
  }
}
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s {
  if (_inside)
    [_title appendString:s];
}
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)el namespaceURI:(NSString *)ns qualifiedName:(NSString *)q {
  if ([el isEqual:@"title"])
    _inside = NO;
  if (![el isEqual:@"programme"])
    return;
  if (_start && _stop && _channel.length && _title.length && [_stop timeIntervalSinceDate:_date] > 0 &&
      [_start timeIntervalSinceDate:_date] < 86400 && [_stop compare:_start] == NSOrderedDescending) {
    if (!self.schedule[_channel])
      self.schedule[_channel] = [NSMutableArray array];
    [self.schedule[_channel] addObject:@{@"start" : _start, @"end" : _stop, @"name" : clean(_title)}];
  }
  _channel = nil;
}
- (NSArray *)eventsAt:(NSDate *)now {
  NSMutableArray *rows = [NSMutableArray array];
  NSRegularExpression *sport = [NSRegularExpression
      regularExpressionWithPattern:@"fútbol|futbol|baloncesto|liga |champions|copa del|tenis|motogp|gran premio|world "
                                   @"cup|euroleague|eurocopa|balonmano|rugby|voleibol|basket|nba | vs\\. |formula "
                                   @"1|fórmula 1|ciclismo|motociclismo|atletismo"
                           options:NSRegularExpressionCaseInsensitive
                             error:nil];
  for (NSDictionary *ch in self.channels) {
    BOOL current = NO;
    for (NSDictionary *e in self.schedule[ch[@"id"]]) {
      if ([e[@"end"] compare:now] != NSOrderedDescending)
        continue;
      BOOL on = [e[@"start"] compare:now] != NSOrderedDescending;
      NSString *name = e[@"name"];
      BOOL sports = [ch[@"group"] isEqual:@"Deportivos"] ||
                    [sport firstMatchInString:name options:0 range:NSMakeRange(0, name.length)] != nil;
      NSMutableDictionary *entry = [ch mutableCopy];
      [entry addEntriesFromDictionary:e];
      entry[@"station"] = ch[@"name"];
      entry[@"live"] = @(on);
      entry[@"sport"] = @(sports);
      if (on)
        current = YES;
      [rows addObject:entry];
    }
    if (!current)
      [rows addObject:ch];
  }
  return rows;
}
@end

static NSString *localizedGenre(NSString *genre) {
  NSDictionary *names = @{
    @"Action" : @"Acción",
    @"Adventure" : @"Aventura",
    @"Comedy" : @"Comedia",
    @"Thriller" : @"Suspense",
    @"Fantasy" : @"Fantasía",
    @"Sci-Fi" : @"Ciencia ficción",
    @"Science Fiction" : @"Ciencia ficción",
    @"Romance" : @"Romance",
    @"Documentary" : @"Documental",
    @"Crime" : @"Crimen",
    @"Mystery" : @"Misterio",
    @"Family" : @"Familiar",
    @"Sport" : @"Deporte",
    @"Horror" : @"Terror",
    @"Animation" : @"Animación",
    @"War" : @"Bélica",
    @"Biography" : @"Biografía",
    @"History" : @"Historia",
    @"Western" : @"Oeste",
    @"Music" : @"Música",
    @"Short" : @"Cortos",
    @"Reality-TV" : @"Reality",
    @"News" : @"Noticias"
  };
  return names[genre] ?: genre;
}
NSArray *MPGCTitles(NSData *data, NSString *kind) {
  id d = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
  if (![d isKindOfClass:NSDictionary.class] || ![d[@"metas"] isKindOfClass:NSArray.class])
    return @[];
  NSMutableArray *out = [NSMutableArray array];
  for (id m in d[@"metas"]) {
    if (![m isKindOfClass:NSDictionary.class] || !str(m[@"name"]).length || !str(m[@"id"]).length)
      continue;
    id genres = m[@"genres"] ?: m[@"genre"];
    if (![genres isKindOfClass:NSArray.class])
      genres = @[];
    NSMutableArray *valid = [NSMutableArray array];
    for (id g in genres)
      if (str(g).length)
        [valid addObject:localizedGenre(g)];
    [out addObject:@{
      @"name" : m[@"name"],
      @"id" : m[@"id"],
      @"type" : str(m[@"type"]).length ? m[@"type"] : kind,
      @"poster" : str(m[@"poster"]),
      @"background" : str(m[@"background"]),
      @"description" : str(m[@"description"]),
      @"genres" : valid,
      @"release" : str(m[@"released"]),
      @"rating" : @([str(m[@"imdbRating"]) doubleValue])
    }];
  }
  return out;
}
NSArray *MPGCFilter(NSArray *items, NSString *query, NSString *kind, NSString *genre) {
  NSMutableArray *result = [NSMutableArray array];
  for (NSDictionary *m in items) {
    if (kind.length && ![m[@"type"] isEqual:kind])
      continue;
    if (genre.length && ![m[@"genres"] containsObject:genre])
      continue;
    NSString *field = [NSString stringWithFormat:@"%@ %@", m[@"name"], m[@"station"] ?: @""];
    if (query.length &&
        [field rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location ==
            NSNotFound)
      continue;
    [result addObject:m];
  }
  return result;
}
long long MPGCVariant(NSData *data) {
  NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (![s hasPrefix:@"#EXTM3U"] || (![s containsString:@"#EXTINF:"] && ![s containsString:@"#EXT-X-STREAM-INF:"]))
    return 0;
  long long score = 1;
  for (NSString *line in [s componentsSeparatedByString:@"\n"])
    if ([line hasPrefix:@"#EXT-X-STREAM-INF:"]) {
      NSRange r = [line rangeOfString:@"BANDWIDTH="];
      if (r.location != NSNotFound)
        score = MAX(score, [[line substringFromIndex:NSMaxRange(r)] longLongValue]);
    }
  return score;
}
