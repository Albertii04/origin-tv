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
// Classify once while parsing. "On air" is a broadcast time, not evidence of a live match.
static NSString *discipline(NSString *title, NSString *category) {
  static NSArray *rules;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSMutableArray *patterns = [NSMutableArray array];
    for (NSArray *pair in @[
      @[@"Baloncesto", @"baloncesto|b[aàá]squet|basket|nba\\b|euroleague|euroliga|liga endesa"],
      @[@"Motor", @"moto ?gp|motociclismo|automovilismo|f[oó]rmula 1|\\bf1\\b|rally|superbike|gran premio"],
      @[@"Raqueta", @"tenis|p[aá]del|tennis|wimbledon|roland garros"],
      @[@"Deportes", @"hockey|balonmano|rugby|voleibol|ciclismo|atletismo|nataci[oó]n|waterpolo|golf|boxeo|ecuestre|global champions|h[ií]pica|fly sky|f[uú]tbol americano"],
      @[@"Fútbol", @"\\bf[uú]tbol\\b|bal[oó]n de oro|ballon d.or|futsal|laliga|la liga ea|champions\\b|liga de campeones|copa del rey|eurocopa|premier league|uefa|rfef|bundesliga|europa league|mundial de clubes"]
    ])
      [patterns addObject:@[pair[0], [NSRegularExpression regularExpressionWithPattern:pair[1]
                                      options:NSRegularExpressionCaseInsensitive error:nil]]];
    rules = patterns;
  });
  if ([@[@"FILM", @"DOCUMENTARY", @"SERIES"] containsObject:category])
    return @"";
  for (NSArray *rule in rules)
    if ([rule[1] firstMatchInString:title options:0 range:NSMakeRange(0, title.length)])
      return rule[0];
  return [category isEqual:@"SPORTS"] ? @"Deportes" : @"";
}

@implementation MPGCGuide {
  NSDate *_date;
  NSDateFormatter *_clock;
  NSString *_channel;
  NSDate *_start, *_stop;
  NSMutableString *_title, *_desc, *_category, *_inside;
  BOOL _liveFlag;
  NSString *_poster;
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
    _title = _desc = _category = _inside = nil;
    _poster = nil;
    _liveFlag = NO;
  }
  if ([el isEqual:@"live"]) _liveFlag = YES;
  if ([el isEqual:@"title"] && _channel.length && !_title) {
    _inside = _title = [NSMutableString string];
  } else if (_channel.length && [el isEqual:@"desc"] && !_desc) {
    _inside = _desc = [NSMutableString string];
  } else if (_channel.length && [el isEqual:@"category"] && !_category) {
    _inside = _category = [NSMutableString string];
  } else if (_channel.length && [el isEqual:@"icon"] && [attrs[@"src"] hasPrefix:@"https://"]) {
    _poster = attrs[@"src"];
  }
}
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s {
  if (_inside.length < 2048)
    [_inside appendString:s];
}
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)el namespaceURI:(NSString *)ns qualifiedName:(NSString *)q {
  if ([el isEqual:@"title"] || [el isEqual:@"desc"] || [el isEqual:@"category"])
    _inside = nil;
  if (![el isEqual:@"programme"])
    return;
  if (_start && _stop && _channel.length && _title.length && [_stop timeIntervalSinceDate:_date] > 0 &&
      [_start timeIntervalSinceDate:_date] < 3 * 86400 && [_stop compare:_start] == NSOrderedDescending) {
    NSString *kind = discipline(_title, clean(_category).uppercaseString ?: @"");
    BOOL extra = [_title rangeOfString:@"resum|gala|bal[oó]n de oro|ballon d.or|repetici[oó]n|diferido|magazine|previa|prèvia|sorteo|tertulia|análisis|estudio estadio|noticias|postpartido|highlights|planeta f[uú]tbol"
                               options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound;
    if (!kind.length && [_start timeIntervalSinceDate:_date] >= 86400) {
      _channel = nil;
      return;
    }
    NSString *title = clean(_title);
    NSString *desc = clean(_desc) ?: @"";
    if ([kind isEqual:@"Fútbol"]) {
      // Some stations put the teams only in the first line of the synopsis.
      NSArray *fields = [desc componentsSeparatedByString:@" | "];
      BOOL recap = [desc.uppercaseString hasPrefix:@"HIGHLIGHTS"] || [desc.uppercaseString hasPrefix:@"RESUMEN"];
      extra |= recap;
      NSString *teams = fields.count > 1 ? fields[1] : [desc componentsSeparatedByString:@". "].firstObject;
      if (teams.length <= 64 && [teams containsString:@" - "] && ![title containsString:@" - "])
        title = [NSString stringWithFormat:@"%@%@ · %@", recap ? @"Resumen · " : @"", teams, title];
    }
    if (!self.schedule[_channel])
      self.schedule[_channel] = [NSMutableArray array];
    [self.schedule[_channel] addObject:@{
      @"discipline" : kind,
      @"liveFlag":@(_liveFlag),
      @"category" : clean(_category).uppercaseString ?: @"",
      @"extra" : @(extra),
      @"start" : _start,
      @"end" : _stop,
      @"name" : title,
      @"description" : desc,
      @"poster" : _poster ?: @""
    }];
  }
  _channel = nil;
}
- (NSArray *)eventsAt:(NSDate *)now {
  NSMutableArray *rows = [NSMutableArray array];
  for (NSDictionary *ch in self.channels) {
    BOOL current = NO;
    for (NSDictionary *e in self.schedule[ch[@"id"]]) {
      if ([e[@"end"] compare:now] != NSOrderedDescending)
        continue;
      BOOL on = [e[@"start"] compare:now] != NSOrderedDescending;
      BOOL sports = [e[@"discipline"] length] > 0;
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

// Competition feeds describe kickoffs, not TV reruns. Never infer a live signal from a channel label.
static NSDictionary *objectMap(id x) { return [x isKindOfClass:NSDictionary.class] ? x : @{}; }
static NSArray *objectList(id x) { return [x isKindOfClass:NSArray.class] ? x : @[]; }
static NSString *club(id x, int provider) {
  NSDictionary *team = objectMap(x);
  if (!provider)
    return str(team[@"nickname"]);
  NSString *es = str(objectMap(objectMap(team[@"translations"])[@"displayName"])[@"ES"]);
  return es.length ? es : str(team[@"internationalName"]);
}

NSArray *MPGCFixtures(NSData *data, int provider) {
  if (!data.length || data.length > 8 * 1024 * 1024)
    return @[];
  if (provider == 0) {
    NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSRange tag = [html rangeOfString:@"id=\"__NEXT_DATA__\""];
    if (!html || tag.location == NSNotFound)
      return @[];
    NSString *tail = [html substringFromIndex:NSMaxRange(tag)];
    NSRange begin = [tail rangeOfString:@">"], end = [tail rangeOfString:@"</script>"];
    if (begin.location == NSNotFound || end.location == NSNotFound || end.location <= NSMaxRange(begin))
      return @[];
    data = [[tail substringWithRange:NSMakeRange(NSMaxRange(begin), end.location - NSMaxRange(begin))]
        dataUsingEncoding:NSUTF8StringEncoding];
  }
  id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if (!provider)
    for (NSString *key in @[@"props", @"pageProps", @"matches", @"laliga-easports"])
      root = objectMap(root)[key];
  if (provider == 2)
    root = objectMap(root)[@"matches"];
  NSMutableArray *out = [NSMutableArray array];
  NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
  for (id raw in objectList(root)) {
    NSDictionary *m = objectMap(raw);
    BOOL uefa = provider == 1;
    NSString *home, *away, *station, *league;
    NSDate *kick;
    if (provider == 2) {
      // Sport HD schedule fallback only. ES includes Latin America. Ignore all embed URLs.
      NSString *name = str(m[@"league"]);
      if (![m[@"sport"] isEqual:@"Football"] ||
          ![@[@"Spain La Liga", @"Europe UEFA Champions League"] containsObject:name] ||
          ![m[@"startTimestamp"] isKindOfClass:NSNumber.class])
        continue;
      uefa = [name hasPrefix:@"Europe"];
      home = str(m[@"team1"]);
      away = str(m[@"team2"]);
      kick = [NSDate dateWithTimeIntervalSince1970:[m[@"startTimestamp"] doubleValue] / 1000];
      station = @"Sport HD · Horario sin confirmar";
    } else {
      NSString *status = str(m[@"status"]).uppercaseString;
      if (![@[@"PREMATCH", @"UPCOMING", @"LIVE", @"IN_PLAY", @"PLAYING", @"HALFTIME", @"INPLAY"] containsObject:status])
        continue;
      home = club(m[uefa ? @"homeTeam" : @"home_team"], provider);
      away = club(m[uefa ? @"awayTeam" : @"away_team"], provider);
      kick = [iso dateFromString:str(uefa ? objectMap(m[@"kickOffTime"])[@"dateTime"] : m[@"time"])];
      NSMutableOrderedSet *channels = [NSMutableOrderedSet orderedSet];
      for (id c in objectList(m[@"channels"])) {
        NSString *channel = str(objectMap(c)[@"name"]);
        if (channel.length)
          [channels addObject:channel];
      }
      if ([channels containsObject:@"DAZN EN ABIERTO"])
        [channels removeObject:@"DAZN"];
      station = uefa ? @"Movistar+ · España" : channels.count ? [channels.array componentsJoinedByString:@" · "] : @"Canal por confirmar";
    }
    if (!home.length || !away.length || !kick || home.length > 100 || away.length > 100)
      continue;
    league = uefa ? @"Champions" : @"LaLiga";
    NSString *title = [NSString stringWithFormat:@"%@ – %@", home, away];
    NSString *(^shield)(NSString *) = ^NSString *(NSString *side) {
      NSDictionary *team = objectMap(m[[side stringByAppendingString:uefa ? @"Team" : @"_team"]]);
      return str(uefa ? team[@"bigLogoUrl"] : objectMap(team[@"shield"])[@"url"]);
    };
    BOOL active = [@[@"LIVE", @"IN_PLAY", @"PLAYING", @"INPLAY"] containsObject:str(m[@"status"]).uppercaseString];
    [out addObject:@{@"homeBadge":shield(@"home"), @"awayBadge":shield(@"away"), @"confirmed":@(active),
                     @"id":[league stringByAppendingString:title], @"name":title, @"start":kick,
                     @"type":@"tv", @"fixture":league, @"station":station, @"sport":@YES,
                     @"description":@"Solo horario. No hay señal en castellano verificada en MPGC.TV."}];
    if (out.count == 150)
      break;
  }
  return out;
}

// Copa del Rey uses the Spanish broadcaster guide for both the draw and channel
// numbers. Require two actual clubs so the televised draw is not a match.
NSArray *MPGCCopa(NSData *data) { return MPGCStationGuide(data, @"Copa del Rey"); }

NSArray *MPGCStationGuide(NSData *data, NSString *kind) {
  if (!data.length || data.length > 3000000)
    return @[];
  NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  fmt.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
  fmt.dateFormat = @"dd/MM/yyyy HH:mm";
  NSRegularExpression *(^regex)(NSString *) = ^NSRegularExpression *(NSString *pattern) {
    return [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
  };
  NSRegularExpression *date = regex(@"[0-9]{2}/[0-9]{2}/[0-9]{4}");
  NSRegularExpression *hour = regex(@"class=\"hora[^\"]*\">\\s*([0-9]{2}:[0-9]{2})\\s*<");
  NSRegularExpression *clubs = regex(@"<span title=\"([^\"]+)\"");
  NSRegularExpression *badges = regex(@"<img src=\"(https://static[.]futbolenlatv[.]com/img/32/[^\"]+)\"");
  NSRegularExpression *stations = regex(@"<li [^>]*title=\"([^\"<>]+)\"");
  NSString *day = nil;
  NSString *competition = kind;
  NSRegularExpression *league = regex(@"(?:<label|<img [^>]*) title=\"([^\"]+)\"");
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *block in [html componentsSeparatedByString:@"<tr"]) {
    NSString *row = [block componentsSeparatedByString:@"</tr>"].firstObject;
    NSRange range = NSMakeRange(0, row.length);
    if ([row containsString:@"cabeceraTabla"]) {
      NSTextCheckingResult *d = [date firstMatchInString:row options:0 range:range];
      day = d ? [row substringWithRange:d.range] : nil;
      continue;
    }
    if ([kind isEqual:@"Fútbol"] && [row containsString:@"cabeceraCompericion"]) {
      NSTextCheckingResult *l = [league firstMatchInString:row options:0 range:range];
      competition = l ? [row substringWithRange:[l rangeAtIndex:1]] : kind;
    }
    if (!day || ![row containsString:@"class=\"local\""] || ![row containsString:@"class=\"visitante\""])
      continue;
    NSTextCheckingResult *h = [hour firstMatchInString:row options:0 range:range];
    NSArray *names = [clubs matchesInString:row options:0 range:range];
    if (!h || names.count < 2)
      continue;
    NSDate *kick = [fmt dateFromString:[day stringByAppendingFormat:@" %@", [row substringWithRange:[h rangeAtIndex:1]]]];
    NSString *home = [row substringWithRange:[names[names.count-2] rangeAtIndex:1]];
    NSString *away = [row substringWithRange:[names.lastObject rangeAtIndex:1]];
    if (!kick || home.length > 100 || away.length > 100)
      continue;
    NSMutableOrderedSet *labels = [NSMutableOrderedSet orderedSet];
    NSString *direct = nil;
    for (NSTextCheckingResult *m in [stations matchesInString:row options:0 range:range]) {
      NSString *label = [[row substringWithRange:[m rangeAtIndex:1]] componentsSeparatedByString:@" ("].firstObject;
      if ([label isEqual:@"La 1"] || [label isEqual:@"La 1 TVE"]) direct = @"La1.TV";
      if ([label isEqual:@"Teledeporte"]) direct = @"TDP.TV";
      if (![label containsString:@"LaLiga TV"] && label.length <= 60)
        [labels addObject:label];
    }
    if ([kind isEqual:@"Baloncesto"]) {
      NSTextCheckingResult *l = [league firstMatchInString:row options:0 range:range];
      competition = l ? [row substringWithRange:[l rangeAtIndex:1]] : kind;
    }
    NSString *title = [NSString stringWithFormat:@"%@ – %@", home, away];
    NSString *round = names.count > 2 ? [row substringWithRange:[names[0] rangeAtIndex:1]] : @"";
    NSString *teams = [row substringFromIndex:[row rangeOfString:@"class=\"local\""].location];
    NSArray *images = [badges matchesInString:teams options:0 range:NSMakeRange(0, teams.length)];
    [out addObject:@{@"homeBadge":images.count >= 2 ? [teams substringWithRange:[images[0] rangeAtIndex:1]] : @"",
        @"awayBadge":images.count >= 2 ? [teams substringWithRange:[images[1] rangeAtIndex:1]] : @"",
        @"id":[NSString stringWithFormat:@"%@-%@-%@",kind,day,title], @"name":title,
        @"start":kick, @"fixture":competition, @"type":@"tv", @"sport":@YES,
        @"station":labels.count ? [labels.array componentsJoinedByString:@" · "] : @"Canal por confirmar",
        @"description":round, @"broadcastID":direct ?: @""}];
    if (out.count >= 128)
      break;
  }
  return out;
}


NSArray *MPGCUpcoming(NSArray *liga, NSArray *uefa, NSArray *fallback, NSDate *now) {
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableSet *seen = [NSMutableSet set];
  BOOL hasLiga = [[liga valueForKey:@"fixture"] containsObject:@"LaLiga"];
  for (NSArray *list in @[liga ?: @[], uefa ?: @[], fallback ?: @[]]) {
    for (NSDictionary *event in list) {
      if (list == fallback && ([event[@"fixture"] isEqual:@"LaLiga"] ? hasLiga : uefa.count))
        continue;
      NSTimeInterval dt = [event[@"start"] timeIntervalSinceDate:now];
      if (dt < -3 * 3600 || dt > 45 * 86400 || [seen containsObject:event[@"id"]])
        continue;
      [seen addObject:event[@"id"]];
      [rows addObject:event];
    }
  }
  return [rows sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]];
}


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
      if (str(g).length && ![valid containsObject:localizedGenre(g)])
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

// Preserve access to the full feed, and derive smaller shelves from its metadata.
// Personalization is local and only uses genres of titles in this provider's feed.
NSArray *MPGCSections(NSArray *items, NSString *format, NSString *genre, NSString *order, NSSet *history) {
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableSet *seen = [NSMutableSet set];
  NSMutableArray *all = [NSMutableArray array];
  NSCountedSet *interests = [NSCountedSet new];
  for (NSDictionary *it in items) {
    if ([seen containsObject:it[@"id"]])
      continue;
    [seen addObject:it[@"id"]];
    [all addObject:it];
    if ([history containsObject:it[@"id"]])
      for (NSString *g in it[@"genres"])
        [interests addObject:g];
  }
  NSArray *pool = MPGCFilter(all, nil, nil, genre);
  if (!pool.count)
    return @[];
  NSMutableSet *signatures = [NSMutableSet set];
  void (^add)(NSString *, NSArray *, NSUInteger) = ^(NSString *name, NSArray *list, NSUInteger max) {
    if (!list.count)
      return;
    NSArray *slice = [list subarrayWithRange:NSMakeRange(0, MIN(list.count, max))];
    NSString *signature = [[[slice subarrayWithRange:NSMakeRange(0, MIN(slice.count, 6))] valueForKey:@"id"]
        componentsJoinedByString:@","];
    if ([signatures containsObject:signature])
      return;
    [signatures addObject:signature];
    [rows addObject:@{@"name" : name, @"kind" : @"poster", @"items" : slice}];
  };
  NSArray * (^sorted)(NSString *) = ^NSArray *(NSString *key) {
    return [pool sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:key
                                                                              ascending:[key isEqual:@"name"]] ]];
  };
  NSString *key = @{@"Título" : @"name", @"Valoración" : @"rating", @"Estreno" : @"release"}[order ?: @""];
  NSString *heading = [NSString stringWithFormat:@"%@ · %@", format, key ? order : @"Populares"];
  if (genre.length)
    heading = [heading stringByAppendingFormat:@" · %@", genre];
  add(heading, key ? sorted(key) : pool, NSUIntegerMax);
  if (pool.count < 3)
    return rows;
  NSArray *rated = [sorted(@"rating")
      filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *d, NSDictionary *bindings) {
        return [d[@"rating"] doubleValue] > 0;
      }]];
  NSArray *fresh = [sorted(@"release")
      filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *d, NSDictionary *bindings) {
        return [d[@"release"] length] > 0;
      }]];
  add([format stringByAppendingString:@" · Más recientes"], fresh, 18);
  NSMutableArray *choices = [NSMutableArray array];
  for (NSDictionary *it in pool) {
    if ([history containsObject:it[@"id"]])
      continue;
    double score = [it[@"rating"] doubleValue];
    if (score <= 0)
      continue;
    for (NSString *g in it[@"genres"])
      score += MIN(3, [interests countForObject:g]) * 1.75;
    NSUInteger rank = [pool indexOfObjectIdenticalTo:it];
    score += 2.75 * (1. - (double)rank / pool.count);
    [choices addObject:@{@"score" : @(score), @"item" : it}];
  }
  [choices sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"score" ascending:NO] ]];
  NSString *why = interests.count ? @"Según lo que estás viendo" : @"Recomendaciones";
  add([NSString stringWithFormat:@"%@ · %@", format, why], [choices valueForKey:@"item"], 16);
  add([format stringByAppendingString:@" · Mejor valoradas"], rated, 20);
  if (key)
    add([format stringByAppendingString:@" · Populares"], pool, 24);
  NSMutableDictionary *groups = [NSMutableDictionary dictionary];
  for (NSDictionary *it in pool)
    for (NSString *g in it[@"genres"]) {
      if ([g isEqual:genre])
        continue;
      if (!groups[g])
        groups[g] = [NSMutableArray array];
      [groups[g] addObject:it];
    }
  NSArray *genres = [groups.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
    NSUInteger x = [groups[a] count], y = [groups[b] count];
    return x == y ? [a localizedCaseInsensitiveCompare:b] : x > y ? NSOrderedAscending : NSOrderedDescending;
  }];
  for (NSString *g in genres) {
    if (rows.count >= 12 || [groups[g] count] < 3)
      break;
    NSString *label = genre.length ? [NSString stringWithFormat:@"%@ y %@", genre, g] : g;
    add([NSString stringWithFormat:@"%@ · %@", format, label], groups[g], 24);
  }
  return rows;
}
// Compare the local kickoff in Spain and both teams before accepting a numbered feed.
static NSSet *teamTokens(NSString *team) {
  NSString *fold = [team.lowercaseString stringByFoldingWithOptions:NSDiacriticInsensitiveSearch
                                                           locale:[NSLocale localeWithLocaleIdentifier:@"es_ES"]];
  NSMutableSet *words = [NSMutableSet set];
  for (NSString *word in [fold componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet])
    if (word.length >= 4 && ![@[@"club", @"real", @"city", @"united", @"madrid", @"atletico", @"deportivo"] containsObject:word])
      [words addObject:word];
  return words;
}

static BOOL sameClub(NSString *a, NSString *b) {
  if ([a localizedCaseInsensitiveCompare:b] == NSOrderedSame)
    return YES;
  if (([a isEqual:@"RC Deportivo"] && [b isEqual:@"Deportivo"]) ||
      ([a isEqual:@"Shakhtar"] && [b isEqual:@"Shakhtar Donetsk"]))
    return YES;
  if ([a containsString:@"Madrid"] || [b containsString:@"Madrid"]) {
    if (![a containsString:@"Madrid"] || ![b containsString:@"Madrid"])
      return NO;
    return [a containsString:@"Real"] == [b containsString:@"Real"];
  }
  return [teamTokens(a) intersectsSet:teamTokens(b)];
}

NSArray *MPGCMatchChannels(NSDictionary *game, NSString *html) {
  NSArray *teams = [game[@"name"] componentsSeparatedByString:@" – "];
  if (teams.count != 2 || !html.length || html.length > 3000000 || !game[@"start"])
    return @[];
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  fmt.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
  fmt.dateFormat = @"dd/MM/yyyy";
  NSString *day = [fmt stringFromDate:game[@"start"]];
  fmt.dateFormat = @"HH:mm";
  NSString *time = [fmt stringFromDate:game[@"start"]];
  BOOL today = NO, cup = [game[@"fixture"] isEqual:@"Champions"];
  NSRegularExpression *clubs = [NSRegularExpression regularExpressionWithPattern:@"<span title=\"([^\"]+)\"" options:0 error:nil];
  NSRegularExpression *channels = [NSRegularExpression regularExpressionWithPattern:
      @"<li [^>]*title=\"(M\\+ Liga de Campeones|M\\+ LALIGA|DAZN LaLiga)(?: ([1-9][0-9]?))?(?: \\([^\"<>]+\\))?\"" options:0 error:nil];
  for (NSString *block in [html componentsSeparatedByString:@"<tr"]) {
    NSString *row = [block componentsSeparatedByString:@"</tr>"].firstObject;
    if ([row containsString:@"cabeceraTabla"]) {
      today = [row containsString:day];
      continue;
    }
    if (!today || ![row containsString:time])
      continue;
    NSArray *names = [clubs matchesInString:row options:0 range:NSMakeRange(0, row.length)];
    if (names.count < 2)
      continue;
    NSString *home = [row substringWithRange:[names[names.count-2] rangeAtIndex:1]];
    NSString *away = [row substringWithRange:[names.lastObject rangeAtIndex:1]];
    if (!sameClub(teams[0], home) || !sameClub(teams[1], away))
      continue;
    NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSet];
    for (NSTextCheckingResult *match in [channels matchesInString:row options:0 range:NSMakeRange(0, row.length)]) {
      NSString *label = [row substringWithRange:[match rangeAtIndex:1]];
      NSString *slug = [label hasPrefix:@"DAZN"] ? @"dazn-laliga" : [label hasSuffix:@"Campeones"] ? @"movistar-liga-campeones" : @"movistar-laliga";
      if (cup != [slug hasSuffix:@"campeones"])
        continue;
      NSRange n = [match rangeAtIndex:2];
      [keys addObject:[slug stringByAppendingString:n.location == NSNotFound ? @"1" : [row substringWithRange:n]]];
    }
    return keys.array;
  }
  return @[];
}

// Only take content IDs. Never fetch playlist-provided HTTP addresses or run any scripts.
NSArray *MPGCOperatorChannels(NSArray *lists) {
  NSMutableDictionary *stations = [NSMutableDictionary dictionary];
  NSRegularExpression *pattern = [NSRegularExpression regularExpressionWithPattern:
      @"^(?:[0-9]+ +)?(DAZN LA ?LIGA|(?:M\\+ +)?LALIGA(?: TV)? HYPERMOTION|(?:M\\+ +)?LALIGA(?: TV)?|(?:M\\+ +)?LIGA DE CAMPEONES|M\\+ DEPORTES|M\\+ VAMOS|MOVISTAR PLUS\\+?|DAZN F1|DAZN EVENTOS|DAZN|BEIN SPORTS?)(?: HD)?(?: ([1-9][0-9]?|Ñ))?(?: (?:FHD|HD|SD|4K))?(?: \\(?((?:FR|TR))\\)?)?$"
      options:0 error:nil];
  NSRegularExpression *link = [NSRegularExpression regularExpressionWithPattern:
      @"^(?:acestream://|http://127\\.0\\.0\\.1:6878/ace/manifest\\.m3u8\\?id=)([a-fA-F0-9]{40})$" options:0 error:nil];

  for (NSString *list in lists) {
    BOOL priority = NO;
    if (list.length > 1500000)
      continue;
    NSString *name = nil;
    for (NSString *raw in [list componentsSeparatedByString:@"\n"]) {
      NSString *line = clean(raw);
      if ([line hasPrefix:@"#EXTINF:"]) {
        priority = [line containsString:@"group-title=\"DAZN\""] || [line hasSuffix:@"--> SPORT TV"] || [line containsString:@"group-title=\"MOVISTAR\""];
        name = clean([[line componentsSeparatedByString:@","].lastObject componentsSeparatedByString:@" -->"].firstObject).uppercaseString;
        continue;
      }
      if (!name || !line.length || [line hasPrefix:@"#"])
        continue;
      NSString *title = name;
      name = nil;
      NSTextCheckingResult *m = [pattern firstMatchInString:title options:0 range:NSMakeRange(0,title.length)];
      NSTextCheckingResult *v = [link firstMatchInString:line options:0 range:NSMakeRange(0,line.length)];
      if (!m || !v)
        continue;
      NSString *brand = [title substringWithRange:[m rangeAtIndex:1]];
      NSRange n = [m rangeAtIndex:2], region = [m rangeAtIndex:3];
      NSString *num = n.location == NSNotFound ? @"1" : [title substringWithRange:n];
      NSString *group = [brand hasPrefix:@"DAZN"] ? @"DAZN" : [brand hasPrefix:@"BEIN"] ? @"beIN SPORTS" : @"Movistar Plus+";
      NSString *base, *slug;
      if ([brand hasSuffix:@"CAMPEONES"]) { base = @"M+ Liga de Campeones"; slug = @"movistar-liga-campeones"; }
      else if ([brand hasSuffix:@"HYPERMOTION"]) { base = @"LaLiga Hypermotion"; slug = @"hypermotion"; }
      else if ([brand hasPrefix:@"DAZN LA"]) { base = @"DAZN LaLiga"; slug = @"dazn-laliga"; }
      else if ([brand containsString:@"LALIGA"]) { base = @"M+ LaLiga"; slug = @"movistar-laliga"; }
      else if ([brand hasSuffix:@"DEPORTES"]) { base = @"M+ Deportes"; slug = @"deportes"; }
      else if ([brand hasSuffix:@"VAMOS"]) { base = @"M+ Vamos"; slug = @"vamos"; }
      else if ([brand hasPrefix:@"MOVISTAR"]) { base = group; slug = @"plus"; }
      else if ([brand hasPrefix:@"BEIN"]) { base = group; slug = @"bein"; }
      else if ([brand isEqual:@"DAZN EVENTOS"]) { base = @"DAZN Eventos"; slug = @"eventos"; }
      else { base = brand; slug = brand; }
      BOOL numbered = ![num isEqual:@"1"] || [base isEqual:@"DAZN"] || [base isEqual:@"DAZN Eventos"] || [slug isEqual:@"bein"];
      NSString *label = numbered ? [base stringByAppendingFormat:@" %@",num] : base;
      NSString *key = [slug stringByAppendingString:num];
      if (region.location != NSNotFound) {
        NSString *country = [title substringWithRange:region];
        key = [key stringByAppendingString:country];
        label = [label stringByAppendingFormat:@" · %@",country];
      }
      if (!stations[key])
        stations[key] = @{@"id":[@"ace:" stringByAppendingString:key], @"key":key, @"name":label,
          @"group":group, @"sport":@YES, @"type":@"tv", @"next":@"Abrir canal · P2P", @"qualities":[NSMutableDictionary dictionary],
          @"tiers":@[[NSMutableOrderedSet orderedSet], [NSMutableOrderedSet orderedSet], [NSMutableOrderedSet orderedSet]]};
      NSUInteger tier = [title hasSuffix:@" SD"] ? 2 : priority ? 0 : 1;
      NSString *cid = [line substringWithRange:[v rangeAtIndex:1]].lowercaseString;
      [stations[key][@"tiers"][tier] addObject:cid];
      for (NSString *q in @[@"4K", @"FHD", @"HD", @"SD"])
        if ([[title componentsSeparatedByString:@" "] containsObject:q]) {
          stations[key][@"qualities"][cid] = q;
          break;
        }
    }
  }
  NSMutableArray *out = [NSMutableArray array];
  for (NSDictionary *ch in stations.allValues) {
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    for (NSOrderedSet *tier in ch[@"tiers"]) [ids unionOrderedSet:tier];
    NSMutableDictionary *entry = [ch mutableCopy];
    [entry removeObjectForKey:@"tiers"];
    entry[@"aceIDs"] = ids.array;
    [out addObject:entry];
  }
  return [out sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedStandardCompare:)]]];
}

NSArray *MPGCOperatorRows(NSArray *channels, NSString *group) {
  NSString *first = @"Primera División", *champions = @"Champions League", *second = @"Segunda División";
  NSMutableOrderedSet *order = [NSMutableOrderedSet orderedSetWithArray:@[first, champions, second]];
  NSMutableDictionary<NSString *, NSMutableArray *> *buckets = [NSMutableDictionary dictionary];
  NSMutableArray *daznLiga = [NSMutableArray array];
  for (NSString *brand in @[@"Movistar Plus+", @"DAZN", @"beIN SPORTS"])
    [order addObject:[@"Otros deportes · " stringByAppendingString:brand]];
  for (NSDictionary *ch in channels) {
    NSString *brand = ch[@"group"] ?: @"Otros", *key = ch[@"key"];
    if (group.length && ![group isEqual:brand]) continue;
    NSString *name;
    if ([key hasPrefix:@"movistar-laliga"]) name = first;
    else if ([key hasPrefix:@"dazn-laliga"]) name = first;
    else if ([key hasPrefix:@"movistar-liga-campeones"]) name = champions;
    else if ([key hasPrefix:@"hypermotion"]) name = second;
    else name = [@"Otros deportes · " stringByAppendingString:brand];
    [order addObject:name];
    if (!buckets[name]) buckets[name] = [NSMutableArray array];
    if ([key hasPrefix:@"dazn-laliga"]) [daznLiga addObject:ch];
    else [buckets[name] addObject:ch];
  }
  // Keep the main M+ LaLiga channel first, preserving natural numbering per operator.
  [buckets[first] addObjectsFromArray:daznLiga];
  NSMutableArray *rows = [NSMutableArray array];
  for (NSString *name in order)
    if (buckets[name].count) [rows addObject:@{@"name":name, @"items":buckets[name]}];
  return rows;
}

NSArray *MPGCAceIDs(NSArray *lists, NSArray *keys) {
  NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
  for (NSDictionary *ch in MPGCOperatorChannels(lists))
    if ([keys containsObject:ch[@"key"]]) [ids addObjectsFromArray:ch[@"aceIDs"]];
  return ids.array;
}

NSTimeInterval MPGCFixtureDuration(NSDictionary *game) {
  return ([game[@"fixture"] isEqual:@"Copa del Rey"] ? 180 : 135) * 60;
}

// A clock or an open channel alone never proves that play has started.
NSArray *MPGCScoreboard(NSData *data, NSString *sport) {
  if (!data.length || data.length > 7000000) return @[];
  NSDictionary *root = objectMap([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
  NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
  NSMutableArray *out = [NSMutableArray array];
  for (id event in objectList(root[@"events"])) {
    NSDictionary *game = objectMap(event);
    NSDictionary *status = objectMap(objectMap(game[@"status"])[@"type"]);
    NSString *stamp = str(game[@"date"]);
    if (stamp.length == 17 && [stamp hasSuffix:@"Z"]) stamp = [[stamp substringToIndex:16] stringByAppendingString:@":00Z"];
    NSDate *start = [iso dateFromString:stamp];
    if (!start) continue;
    BOOL active = [status[@"state"] isEqual:@"in"] && ![status[@"completed"] isEqual:@YES] &&
      [str(status[@"name"]) rangeOfString:@"DELAY|POSTPON|SUSPEND|HALFTIME|BREAK|CANCEL" options:NSRegularExpressionSearch].location == NSNotFound;
    if ([sport isEqual:@"f1"]) {
      // The event covers the whole weekend. Only count an active race session.
      for (id raw in objectList(game[@"competitions"])) {
        NSDictionary *session = objectMap(raw);
        if ([objectMap(objectMap(session[@"status"])[@"type"])[@"state"] isEqual:@"in"] &&
            [objectMap(session[@"type"])[@"abbreviation"] isEqual:@"Race"])
          [out addObject:@{@"race":str(game[@"name"]), @"active":@YES}];
      }
      continue;
    }
    NSMutableDictionary *item = [@{@"start":start, @"active":@(active), @"state":str(status[@"state"])} mutableCopy];
    for (id raw in objectList(objectMap(objectList(game[@"competitions"]).firstObject)[@"competitors"])) {
      NSDictionary *competitor = objectMap(raw), *team = objectMap(competitor[@"team"]);
      NSString *side = str(competitor[@"homeAway"]);
      if (![@[@"home", @"away"] containsObject:side]) continue;
      item[side] = str(team[@"displayName"]);
      NSString *url = str(team[@"logo"]);
      if ([url hasPrefix:@"https://a.espncdn.com/"]) item[[side stringByAppendingString:@"Badge"]] = url;
    }
    if ([item[@"home"] length] && [item[@"away"] length]) [out addObject:item];
  }
  return out;
}

NSArray *MPGCVerifiedGames(NSArray *schedule, NSArray *scores) {
  NSMutableArray *out = [NSMutableArray array];
  for (NSDictionary *game in schedule) {
    NSArray *names = [game[@"name"] componentsSeparatedByString:@" – "];
    NSMutableDictionary *entry = [game mutableCopy];
    for (NSDictionary *score in scores) {
      if (names.count != 2 || !score[@"start"] || fabs([game[@"start"] timeIntervalSinceDate:score[@"start"]]) > 900 ||
          !sameClub(names[0], score[@"home"]) || !sameClub(names[1], score[@"away"])) continue;
      entry[@"confirmed"] = score[@"active"];
      if ([score[@"state"] isEqual:@"post"]) entry[@"finished"] = @YES;
      for (NSString *key in @[@"homeBadge", @"awayBadge"])
        if (score[key]) entry[key] = score[key];
      break;
    }
    if (!entry[@"finished"]) [out addObject:entry];
  }
  return out;
}

static BOOL competitive(NSDictionary *e) {
  if ([e[@"extra"] boolValue] || ![e[@"sport"] boolValue]) return NO;
  NSString *title = [NSString stringWithFormat:@"%@ %@",e[@"name"],e[@"description"] ?: @""];
  if ([title rangeOfString:@"resumen|repetici[oó]n|diferido|redifusi[oó]n|replay|highlights|previa|tertulia|magazine|documental|entrevista|informativo|postpartido|sorteo|gala|rueda de prensa|conexi[oó]n en directo" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location != NSNotFound) return NO;
  BOOL live = [e[@"liveFlag"] boolValue] || [title rangeOfString:@"en directo|en viu|en vivo|^directo[: ]|\\(directo\\)|\\(live\\)" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location != NSNotFound;
  return live && [title rangeOfString:@" - | – | vs[.]? |partido|final|jornada|carrera|gran premio|etapa|prueba|campeonato|torneo|combate|clasificaci[oó]n|semifinal|play.off|liga|grand prix|marat[oó]n" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location != NSNotFound;
}

// A fixture in another league needs both a live score and a specific local broadcaster.
// Never map a generic subscription or a league name to a guessed channel.
NSArray *MPGCExtraGames(NSArray *listings, NSArray *scores, NSArray *known, NSArray *stations) {
  NSMutableArray *out = [NSMutableArray array];
  NSMutableSet *seen = [NSMutableSet setWithArray:[known valueForKey:@"name"]];
  for (NSDictionary *game in MPGCVerifiedGames(listings, scores)) {
    if (![game[@"confirmed"] boolValue] || [seen containsObject:game[@"name"]] ||
        [@[@"Copa del Rey", @"LaLiga", @"LaLiga EA Sports", @"Champions League"] containsObject:game[@"fixture"]]) continue;
    NSArray *labels = [game[@"station"] componentsSeparatedByString:@" · "];
    for (NSDictionary *channel in stations) {
      BOOL match = [channel[@"id"] isEqual:game[@"broadcastID"]];
      for (NSString *label in labels) {
        if ([label isEqual:@"DAZN"] || [label isEqual:@"Movistar+"]) continue;
        if ([label caseInsensitiveCompare:channel[@"name"]] == NSOrderedSame) match = YES;
      }
      if (!match) continue;
      NSMutableDictionary *item = [game mutableCopy];
      item[@"tune"] = channel;
      item[@"station"] = channel[@"name"];
      [seen addObject:game[@"name"]];
      [out addObject:item];
      break;
    }
  }
  return out;
}

NSArray *MPGCLiveBroadcasts(NSArray *events, NSArray *operators, NSArray *scores, NSDate *now) {
  NSMutableArray *out = [NSMutableArray arrayWithArray:events ?: @[]];
  for (NSDictionary *score in scores) {
    if (![score[@"active"] boolValue]) continue;
    if (score[@"race"]) {
      for (NSDictionary *op in operators) {
        if (![op[@"name"] isEqual:@"DAZN F1"]) continue;
        NSMutableDictionary *race = [op mutableCopy];
        [race removeObjectForKey:@"key"];
        [race addEntriesFromDictionary:@{@"name":score[@"race"], @"station":op[@"name"], @"start":now,
          @"live":@YES, @"confirmed":@YES, @"discipline":@"Motor", @"description":@"Fórmula 1"}];
        [out addObject:race];
        break;
      }
      continue;
    }
    for (NSUInteger i = 0; i < events.count; ++i) {
      NSDictionary *e = events[i];
      if (![e[@"live"] boolValue] || ![e[@"sport"] boolValue] || [e[@"extra"] boolValue] ||
          fabs([e[@"start"] timeIntervalSinceDate:score[@"start"]]) > 1200) continue;
      NSString *name = [e[@"name"] componentsSeparatedByString:@" · "].firstObject;
      if ([name rangeOfString:@"replay|diferido|resumen|repetici" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location != NSNotFound) continue;
      NSArray *teams = [[name stringByReplacingOccurrencesOfString:@" – " withString:@" - "] componentsSeparatedByString:@" - "];
      if (teams.count != 2 || !sameClub(teams[0], score[@"home"]) || !sameClub(teams[1], score[@"away"])) continue;
      NSMutableDictionary *item = [e mutableCopy];
      item[@"confirmed"] = @YES;
      out[i] = item;
    }
  }
  return out;
}

NSArray *MPGCSportsHighlights(NSArray *rows) {
  NSMutableArray *next = [NSMutableArray array];
  for (NSDictionary *row in rows) {
    if ([row[@"name"] isEqual:@"Ahora en deportes"]) return row[@"items"];
    for (NSDictionary *it in row[@"items"])
      if (it[@"fixture"] && !it[@"started"]) [next addObject:it];
  }
  return [next sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]];
}

// A kickoff is an estimate. Only XMLTV can tell us what a channel currently lists.
NSArray *MPGCSportsRows(NSArray *events, NSArray *channels, NSArray *schedule, NSDate *now) {
  NSMutableArray *rows = [NSMutableArray array];
  void (^add)(NSString *, NSArray *) = ^(NSString *name, NSArray *items) {
    if (items.count)
      [rows addObject:@{@"name":name, @"kind":@"tv", @"items":items}];
  };
  NSMutableArray *on = [NSMutableArray array], *soon = [NSMutableArray array], *stations = [NSMutableArray array];
  NSMutableDictionary *current = [NSMutableDictionary dictionary], *groups = [NSMutableDictionary dictionary];
  NSMutableArray *pending = [NSMutableArray array];
  for (NSDictionary *game in schedule) {
    NSTimeInterval dt = [game[@"start"] timeIntervalSinceDate:now];
    if (dt < -MPGCFixtureDuration(game) && ![game[@"confirmed"] boolValue]) continue;
    if (dt <= 0 || [game[@"confirmed"] boolValue]) {
      NSMutableDictionary *item = [game mutableCopy];
      item[@"started"] = @YES;
      [([game[@"confirmed"] boolValue] ? on : pending) addObject:item];
    } else {
      NSString *league = game[@"fixture"];
      if (!groups[league]) groups[league] = [NSMutableArray array];
      [groups[league] addObject:game];
      if (dt < 86400) [soon addObject:game];
    }
  }
  for (NSDictionary *e in events) {
    if (!e[@"start"] || (![e[@"sport"] boolValue] && ![e[@"group"] isEqual:@"Deportivos"])) continue;
    if ([e[@"live"] boolValue]) current[e[@"id"]] = e[@"name"];
    if ([@[@"FILM", @"SERIES"] containsObject:e[@"category"] ?: @""]) continue;
    if ([e[@"live"] boolValue]) {
      if (competitive(e) || [e[@"confirmed"] boolValue]) {
        NSMutableDictionary *direct = [e mutableCopy];
        direct[@"confirmed"] = @YES;
        [on addObject:direct];
      }
    } else {
      [soon addObject:e];
    }
  }
  for (NSDictionary *ch in channels) {
    if (![ch[@"group"] isEqual:@"Deportivos"]) continue;
    NSMutableDictionary *tile = [ch mutableCopy];
    tile[@"sport"] = @YES;
    tile[@"next"] = current[ch[@"id"]] ?: @"Ver canal";
    [stations addObject:tile];
  }
  [soon sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]];
  [on sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
    NSInteger (^rank)(NSDictionary *) = ^NSInteger(NSDictionary *e) {
      if ([e[@"fixture"] isEqual:@"Champions"]) return 0;
      if (e[@"fixture"] || [e[@"discipline"] isEqual:@"Motor"]) return 1;
      if ([e[@"discipline"] isEqual:@"Fútbol"] || [e[@"discipline"] isEqual:@"Baloncesto"]) return 2;
      return 3;
    };
    return [@(rank(a)) compare:@(rank(b))];
  }];
  add(@"Ahora en deportes", on);
  add(@"En horario de juego · Sin confirmar", pending);
  add(@"Canales deportivos", stations);
  // The full guide remains searchable in the discipline and competition rows.
  add(@"Próximas emisiones", [soon subarrayWithRange:NSMakeRange(0, MIN(24, soon.count))]);
  for (NSString *league in [NSOrderedSet orderedSetWithArray:[schedule valueForKey:@"fixture"]])
    add(league, groups[league]);
  for (NSDictionary *e in soon) {
    if (e[@"fixture"]) continue;
    NSString *key = [e[@"extra"] boolValue] ? @"Programas y galas" : e[@"discipline"];
    if (!key.length || [key isEqual:@"Deportes"]) key = @"Otros deportes";
    if (!groups[key]) groups[key] = [NSMutableArray array];
    [groups[key] addObject:e];
  }
  for (NSString *key in @[@"Motor", @"Baloncesto", @"Raqueta", @"Fútbol", @"Otros deportes", @"Programas y galas"])
    add(key, groups[key]);
  return rows;
}

// Only request the named Spanish feed. A numbered overflow channel is not the main channel.
static NSString *listingStation(NSDictionary *game) {
  for (NSString *label in [game[@"station"] componentsSeparatedByString:@" · "]) {
    NSString *s = label.uppercaseString;
    if ([s hasPrefix:@"M+ LALIGA"] || [s hasPrefix:@"M+ LIGA DE CAMPEONES"] ||
        [s hasPrefix:@"M+ VAMOS"] || [s hasPrefix:@"DAZN LALIGA"]) return s;
  }
  return nil;
}

static NSDateFormatter *listingClock(NSString *pattern) {
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
  fmt.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Madrid"];
  fmt.dateFormat = pattern;
  return fmt;
}

NSString *MPGCListingURL(NSDictionary *game) {
  NSString *station = listingStation(game);
  if (!station || !game[@"start"]) return nil;
  NSString *code = @{@"M+ LALIGA":@"mliga", @"M+ LALIGA 2":@"mlig1", @"M+ LALIGA 3":@"mlig2",
    @"M+ LALIGA 4":@"mlig3", @"M+ LIGA DE CAMPEONES":@"chapio", @"M+ LIGA DE CAMPEONES 2":@"chap1",
    @"M+ LIGA DE CAMPEONES 3":@"chap2", @"M+ LIGA DE CAMPEONES 4":@"chap3", @"M+ LIGA DE CAMPEONES 5":@"chap4",
    @"M+ VAMOS":@"vamosd", @"M+ VAMOS 2":@"vam2sd", @"DAZN LALIGA":@"daznli", @"DAZN LALIGA 2":@"daznl2"}[station];
  if (!code) return nil;
  return [NSString stringWithFormat:@"https://www.movistarplus.es/programacion-tv/%@/%@", code,
          [listingClock(@"yyyy-MM-dd") stringFromDate:game[@"start"]]];
}

NSDictionary *MPGCListing(NSDictionary *game, NSData *data, NSDate *now) {
  if (!data.length || data.length > 2000000) return nil;
  NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  NSString *station = listingStation(game);
  NSArray *teams = [game[@"name"] componentsSeparatedByString:@" – "];
  if (!html || !station || teams.count != 2 || !game[@"start"]) return nil;
  NSString *date = [listingClock(@"EEEE d 'de' MMMM") stringFromDate:game[@"start"]];
  NSString *heading = [NSString stringWithFormat:@"<title>Programación TV de %@ %@",station,date];
  if ([html rangeOfString:heading options:NSCaseInsensitiveSearch].location == NSNotFound) return nil;
  NSRegularExpression *row = [NSRegularExpression regularExpressionWithPattern:
    @"<li class=\"title\">([^<]+)</li>\\s*</ul>\\s*</li>\\s*<li class=\"time\">\\s*([0-9]{2}:[0-9]{2})" options:0 error:nil];
  NSDateFormatter *clock = listingClock(@"yyyy-MM-dd HH:mm");
  NSString *day = [listingClock(@"yyyy-MM-dd") stringFromDate:game[@"start"]];
  NSString *airing = nil;
  NSDate *begin = nil;
  for (NSTextCheckingResult *r in [row matchesInString:html options:0 range:NSMakeRange(0,html.length)]) {
    NSString *title = clean([html substringWithRange:[r rangeAtIndex:1]]);
    NSString *hour = [html substringWithRange:[r rangeAtIndex:2]];
    NSDate *time = [clock dateFromString:[day stringByAppendingFormat:@" %@",hour]];
    if (!time) continue;
    if ([time compare:now] != NSOrderedDescending && (!begin || [time compare:begin] == NSOrderedDescending)) {
      airing = title;
      begin = time;
    }
  }
  if (!airing || fabs([game[@"start"] timeIntervalSinceDate:now]) > 6 * 3600) return nil;
  NSDate *start = nil;
  BOOL matches = NO;
  for (NSTextCheckingResult *r in [row matchesInString:html options:0 range:NSMakeRange(0,html.length)]) {
    NSString *title = clean([html substringWithRange:[r rangeAtIndex:1]]);
    if ([title rangeOfString:@"previa|post |resumen|repetici|magazine" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location != NSNotFound) continue;
    NSArray *clubs = [[title componentsSeparatedByString:@": "].lastObject componentsSeparatedByString:@" - "];
    if (clubs.count != 2 || !sameClub(teams[0], clubs[0]) || !sameClub(teams[1], clubs[1])) continue;
    NSDate *time = [clock dateFromString:[day stringByAppendingFormat:@" %@",[html substringWithRange:[r rangeAtIndex:2]]]];
    if (!time || fabs([time timeIntervalSinceDate:game[@"start"]]) > 1800) continue;
    start = time;
    matches = [start isEqualToDate:begin];
    break;
  }
  BOOL placeholder = [airing caseInsensitiveCompare:station] == NSOrderedSame;
  return @{@"empty":@(placeholder), @"same":@(matches), @"title":airing, @"from":start ?: NSNull.null,
           @"conflict":@(!matches && !placeholder && [game[@"start"] compare:now] != NSOrderedDescending &&
                         [airing containsString:@" - "] && [airing rangeOfString:@"previa" options:NSCaseInsensitiveSearch].location == NSNotFound)};
}

@implementation MPGCLiveRecovery {
  NSCache *_history;
  NSMutableSet *_retried;
}
- (instancetype)init {
  if ((self = [super init])) {
    _history = [NSCache new];
    _history.countLimit = 256;
  }
  return self;
}
- (void)reset { _retried = nil; }
- (void)record:(NSString *)cid playing:(BOOL)playing now:(double)now {
  if (cid) [_history setObject:@[@(playing), @(now)] forKey:cid];
}
- (NSMutableArray *)automaticQueue:(NSArray *)ids now:(double)now {
  _retried = [NSMutableSet set];
  NSMutableArray *good = [NSMutableArray array], *unknown = [NSMutableArray array], *poor = [NSMutableArray array];
  for (NSString *cid in ids) {
    NSArray *state = [_history objectForKey:cid];
    BOOL playing = [state.firstObject boolValue];
    double age = now - [state.lastObject doubleValue];
    if (!state || age < 0 || age >= (playing ? 900 : 180))
      [unknown addObject:cid];
    else
      [(playing ? good : poor) addObject:cid];
  }
  [good addObjectsFromArray:unknown];
  [good addObjectsFromArray:poor];
  return good;
}
- (BOOL)retry:(NSString *)cid afterPlayback:(double)seconds queue:(NSMutableArray *)queue {
  // Manual playback never creates a retry set. Other candidates race in parallel.
  if (!_retried || !cid || !queue || seconds < 20 || [_retried containsObject:cid]) return NO;
  [_retried addObject:cid];
  [queue removeObject:cid];
  [queue insertObject:cid atIndex:0];
  return YES;
}
@end
