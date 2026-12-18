#import "MPGCData.h"
#include <assert.h>
int main(int argc, char **argv) {
  @autoreleasepool {
    MPGCLiveRecovery *recovery = [MPGCLiveRecovery new];
    NSArray *original = @[@"frozen", @"unknown", @"playing", @"other"];
    [recovery record:@"playing" playing:YES now:10];
    [recovery record:@"frozen" playing:NO now:11];
    NSMutableArray *order = [recovery automaticQueue:original now:12];
    assert(([order isEqual:@[@"playing", @"unknown", @"other", @"frozen"]]));
    assert([original.firstObject isEqual:@"frozen"]);
    [order removeObjectAtIndex:0];
    assert(![recovery retry:@"playing" afterPlayback:19 queue:order]);
    assert([recovery retry:@"playing" afterPlayback:20 queue:order]);
    assert(([order isEqual:@[@"playing", @"unknown", @"other", @"frozen"]]));
    [order removeObjectAtIndex:0];
    assert(![recovery retry:@"playing" afterPlayback:60 queue:order]);
    assert(order.count == 3);
    [recovery reset];
    assert(![recovery retry:@"manual" afterPlayback:90 queue:order]);
    assert(([[recovery automaticQueue:original now:191] isEqual:@[@"playing", @"frozen", @"unknown", @"other"]]));
    assert([[recovery automaticQueue:original now:920] isEqual:original]);
    assert([recovery retry:@"playing" afterPlayback:40 queue:order]);
    NSArray *c = [MPGCGuide
        channelsFromM3U:
            @"#EXTM3U\n#EXTINF:-1 tvg-id=\"1\" group-title=\"Deportivos\",Uno\nhttps://test.invalid/a.m3u8\n#EXTINF:-1 "
            @"tvg-id=\"1\",Uno\nhttps://test.invalid/b.m3u8\n"];
    assert(c.count == 1 && [c[0][@"sources"] count] == 2);
    assert(!MPGCVariant([@"<html>no</html>" dataUsingEncoding:4]));
    assert(MPGCVariant([@"#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=2000000\na\n" dataUsingEncoding:4]) == 2000000);
    NSDate *now = [NSDate dateWithTimeIntervalSince1970:0];
    MPGCGuide *g = [MPGCGuide guide:[@"<tv><programme channel='1' start='19700101000000 +0000' stop='19700101010000 "
                                     @"+0000'><title>Fútbol</title><desc>Partido de hoy</desc><icon "
                                     @"src='https://test.invalid/1.jpg'/></programme></tv>" dataUsingEncoding:4]
                                 at:now];
    g.channels = c;
    NSArray *a = [g eventsAt:now];
    assert([a[0][@"live"] boolValue] && [a[0][@"sport"] boolValue]);
    assert([a[0][@"description"] isEqual:@"Partido de hoy"] && [a[0][@"poster"] hasSuffix:@"1.jpg"]);
    assert([MPGCFilter(a, @"futbol", @"tv", nil) count] == 1);
    assert(![g eventsAt:[NSDate dateWithTimeIntervalSince1970:3600]][0][@"live"]);
    NSString *fixtures = @"<tv>"
      @"<programme channel='1' start='19700101000000 +0000' stop='19700101010000 +0000'>"
      @"<title>Resumen Copa del Rey: A - B</title><category>SPORTS</category></programme>"
      @"<programme channel='1' start='19700101010000 +0000' stop='19700101020000 +0000'>"
      @"<title>Basketball Champions League: A - B</title></programme>"
      @"<programme channel='1' start='19700101020000 +0000' stop='19700101030000 +0000'>"
      @"<title>Global Champions League</title><category>SPORTS</category></programme>"
      @"<programme channel='1' start='19700101030000 +0000' stop='19700101040000 +0000'>"
      @"<title>LaLiga</title><desc>HIGHLIGHTS | Norte - Sur | T1</desc></programme>"
      @"<programme channel='1' start='19700103000000 +0000' stop='19700103010000 +0000'>"
      @"<title>Liga de Campeones F: A - B</title></programme>"
      @"<programme channel='1' start='19700104000000 +0000' stop='19700104010000 +0000'>"
      @"<title>Fútbol</title></programme></tv>";
    g = [MPGCGuide guide:[fixtures dataUsingEncoding:4] at:now];
    g.channels = c;
    a = [g eventsAt:now];
    assert(a.count == 5 && [a[0][@"extra"] boolValue] && [a[0][@"discipline"] isEqual:@"Fútbol"]);
    assert([a[1][@"discipline"] isEqual:@"Baloncesto"]);
    assert([a[2][@"discipline"] isEqual:@"Deportes"]);
    assert([a[3][@"extra"] boolValue] && [a[3][@"name"] containsString:@"Norte - Sur"]);
    assert([a[4][@"discipline"] isEqual:@"Fútbol"] && ![a[4][@"live"] boolValue]);
    assert([[g eventsAt:[now dateByAddingTimeInterval:172800]][0][@"live"] boolValue]);
    NSString *sportXML = @"<tv><programme channel='2' start='19700101000000 +0000' stop='19700101010000 +0000'>"
      @"<title>Fórmula 1 · Carrera en directo</title></programme>"
      @"<programme channel='1' start='19700101000000 +0000' stop='19700101010000 +0000'>"
      @"<title>Especial sin categoría</title></programme>"
      @"<programme channel='2' start='19700101010000 +0000' stop='19700101020000 +0000'>"
      @"<title>Gala del Balón de Oro</title></programme></tv>";
    g = [MPGCGuide guide:[sportXML dataUsingEncoding:4] at:now];
    g.channels = @[c[0], @{@"id":@"2", @"name":@"Dos", @"group":@"Generalistas"},
                   @{@"id":@"3", @"name":@"Tres", @"group":@"Deportivos"}];
    NSArray *sports = MPGCSportsRows([g eventsAt:now], g.channels, @[], now);
    assert([sports[0][@"items"] count] == 1 && [sports[0][@"items"][0][@"discipline"] isEqual:@"Motor"]);
    assert([sports[1][@"items"] count] == 2 && [sports[1][@"items"][0][@"next"] isEqual:@"Especial sin categoría"]);
    assert([sports[1][@"items"][1][@"next"] isEqual:@"Ver canal"]);
    assert([sports[2][@"items"][0][@"name"] containsString:@"Balón de Oro"]);
    assert([sports.lastObject[@"name"] isEqual:@"Programas y galas"]);
    NSDictionary *film = @{@"start":now, @"live":@YES, @"group":@"Deportivos", @"category":@"FILM",
                           @"id":@"1", @"name":@"Película"};
    sports = MPGCSportsRows(@[film], c, @[], now);
    assert(sports.count == 1 && [sports[0][@"items"][0][@"next"] isEqual:@"Película"]);
    NSDictionary *cupGame = @{@"start":now, @"fixture":@"Copa del Rey"};
    NSDictionary *liga = @{@"start":now, @"fixture":@"LaLiga"};
    sports = MPGCSportsRows(@[], @[], @[cupGame, liga], [now dateByAddingTimeInterval:150 * 60]);
    assert(sports.count == 1 && [sports[0][@"items"] count] == 1 && [sports[0][@"items"][0][@"started"] boolValue]);
    assert(!MPGCSportsRows(@[], @[], @[cupGame], [now dateByAddingTimeInterval:181 * 60]).count);
    assert(![sports.firstObject[@"name"] isEqual:@"Ahora en deportes"]);
    NSString *score = @"{\"events\":[{\"date\":\"1970-01-01T00:00Z\",\"status\":{\"type\":{\"state\":\"in\",\"name\":\"STATUS_IN_PROGRESS\"}},"
      @"\"competitions\":[{\"competitors\":[{\"homeAway\":\"home\",\"team\":{\"displayName\":\"Norte\"}},"
      @"{\"homeAway\":\"away\",\"team\":{\"displayName\":\"Sur\"}}]}]}]}";
    NSDictionary *game = @{@"start":now, @"name":@"Norte – Sur", @"fixture":@"LaLiga"};
    for (NSString *state in @[@"IN_PROGRESS", @"HALFTIME", @"DELAYED", @"SUSPENDED"]) {
      NSArray *scores = MPGCScoreboard([[score stringByReplacingOccurrencesOfString:@"IN_PROGRESS" withString:state] dataUsingEncoding:4], @"teams");
      assert(scores.count == 1);
      NSArray *verified = MPGCVerifiedGames(@[game], scores);
      sports = MPGCSportsRows(@[], @[], verified, now);
      assert([sports.firstObject[@"name"] isEqual:@"Ahora en deportes"] == [state isEqual:@"IN_PROGRESS"]);
    }
    NSArray *activeScores = MPGCScoreboard([score dataUsingEncoding:4], @"teams");
    NSDictionary *other = @{@"start":now, @"name":@"Norte – Sur", @"fixture":@"Premier League", @"station":@"DAZN 2"};
    NSDictionary *station = @{@"name":@"DAZN 2", @"id":@"d2"};
    assert(MPGCExtraGames(@[other], activeScores, @[], @[station]).firstObject[@"tune"] == station);
    assert(!MPGCExtraGames(@[other], activeScores, @[], @[@{@"name":@"DAZN 1"}]).count);
    assert(!MPGCExtraGames(@[other], activeScores, @[game], @[station]).count);
    assert(!MPGCExtraGames(@[other], @[], @[], @[station]).count);
    NSString *raceData = @"{\"events\":[{\"date\":\"1970-01-01T00:00Z\",\"name\":\"Grand Prix\",\"competitions\":["
      @"{\"status\":{\"type\":{\"state\":\"in\"}},\"type\":{\"abbreviation\":\"Race\"}}]}]}";
    assert(MPGCScoreboard([raceData dataUsingEncoding:4], @"f1").count == 1);
    assert(!MPGCScoreboard([[raceData stringByReplacingOccurrencesOfString:@"Race" withString:@"FP1"] dataUsingEncoding:4], @"f1").count);
    NSDictionary *rerun = @{@"start":now, @"live":@YES, @"sport":@YES, @"name":@"Final en directo · Repetición", @"id":@"tv"};
    assert(!MPGCSportsRows(@[rerun], @[], @[], now).count);
    NSDictionary *race = @{@"race":@"Grand Prix", @"active":@YES};
    NSArray *races = MPGCLiveBroadcasts(@[], @[@{@"id":@"f1", @"name":@"DAZN F1", @"sport":@YES}], @[race], now);
    assert([MPGCSportsHighlights(MPGCSportsRows(races, @[], @[], now)).firstObject[@"station"] isEqual:@"DAZN F1"]);
    NSString *fixturesJSON = @"{\"matches\":[{\"league\":\"Spain La Liga\",\"sport\":\"Football\","
      @"\"team1\":\"Norte\",\"team2\":\"Sur\",\"startTimestamp\":3600000,"
      @"\"channels\":[{\"language\":\"ES\",\"links\":[\"https://test.invalid/player\"]}]},"
      @"{\"league\":\"Spain Copa del Rey\",\"sport\":\"Football\",\"team1\":\"A\",\"team2\":\"B\",\"startTimestamp\":1000}]}";
    NSArray *backup = MPGCFixtures([fixturesJSON dataUsingEncoding:4], 2);
    assert(backup.count == 1 && !backup[0][@"sources"] && !backup[0][@"live"]);
    NSString *official = @"<script id=\"__NEXT_DATA__\">{\"props\":{\"pageProps\":{\"matches\":{\"laliga-easports\":["
      @"{\"home_team\":{\"nickname\":\"Norte\"},\"away_team\":{\"nickname\":\"Sur\"},\"status\":\"PreMatch\","
      @"\"time\":\"1970-01-01T01:00:00Z\",\"channels\":[{\"name\":\"DAZN\"},{\"name\":\"DAZN EN ABIERTO\"}]}"
      @"]}}}}</script>";
    NSArray *league = MPGCFixtures([official dataUsingEncoding:4], 0);
    assert(league.count == 1 && [league[0][@"station"] isEqual:@"DAZN EN ABIERTO"]);
    NSString *cup = @"[{\"status\":\"UPCOMING\",\"homeTeam\":{\"internationalName\":\"A\"},"
      @"\"awayTeam\":{\"internationalName\":\"B\"},\"kickOffTime\":{\"dateTime\":\"1970-01-02T01:00:00Z\"}},null]";
    NSArray *champions = MPGCFixtures([cup dataUsingEncoding:4], 1);
    assert(champions.count == 1 && [champions[0][@"fixture"] isEqual:@"Champions"]);
    assert(MPGCUpcoming(league, champions, backup, now).count == 2);
    assert(MPGCUpcoming(nil, champions, backup, now).count == 2);
    assert(!MPGCUpcoming(league, nil, backup, [now dateByAddingTimeInterval:20000]).count);
    assert(!MPGCFixtures([@"{}" dataUsingEncoding:4], 0).count);

    NSString *grid = @"<tr class=\"cabeceraTabla\"><td>01/01/1970</td></tr>"
      @"<tr><td>02:00</td><span title=\"Norte\"></span><span title=\"Sur\"></span>"
      @"<li title=\"M+ LALIGA 2 (M57 O112)\"></li></tr>";
    NSArray *keys = MPGCMatchChannels(league[0], grid);
    assert(keys.count == 1 && [keys[0] isEqual:@"movistar-laliga2"]);
    assert(!MPGCMatchChannels(league[0], [grid stringByReplacingOccurrencesOfString:@"Norte" withString:@"Este"]).count);
    assert(!MPGCMatchChannels(league[0], [grid stringByReplacingOccurrencesOfString:@"02:00" withString:@"02:30"]).count);
    NSString *playlist = @"#EXTM3U\n#EXTINF:-1, 01 M+ LALIGA\nacestream://1111111111111111111111111111111111111111\n"
      @"#EXTINF:-1, 02 M+ LALIGA 2\nacestream://2222222222222222222222222222222222222222\n"
      @"#EXTINF:-1, M+ LALIGA 2\nhttps://test.invalid/?id=3333333333333333333333333333333333333333\n"
      @"#EXTINF:-1, M+ LALIGA 2\nacestream://bad\n"
      @"#EXTINF:-1, M+ LALIGA 2 SD --> example\nhttp://127.0.0.1:6878/ace/manifest.m3u8?id=4444444444444444444444444444444444444444";
    NSArray *ids = MPGCAceIDs(@[playlist,playlist],keys);
    assert(ids.count == 2 && [ids.firstObject hasPrefix:@"222"] && [ids.lastObject hasPrefix:@"444"]);

    NSString *ops = @"#EXTINF:-1,DAZN F1 HD\nacestream://1111111111111111111111111111111111111111\n"
      @"#EXTINF:-1,DAZN F1 SD\nacestream://2222222222222222222222222222222222222222\n"
      @"#EXTINF:-1,beIN Sports 1 (TR)\nacestream://3333333333333333333333333333333333333333\n"
      @"#EXTINF:-1,Bein Sport 1 FR\nacestream://4444444444444444444444444444444444444444\n"
      @"#EXTINF:-1,M+ Vamos\nacestream://5555555555555555555555555555555555555555\n"
      @"#EXTINF:-1,DAZN 1\nhttps://test.invalid/not-a-stream\n";
    NSArray *stationsByName = @[
      @{@"key":@"dazn-laliga1", @"group":@"DAZN"},
      @{@"key":@"hypermotion1", @"group":@"Movistar Plus+"},
      @{@"key":@"movistar-deportes1", @"group":@"Movistar Plus+"},
      @{@"key":@"movistar-laliga1", @"group":@"Movistar Plus+"},
      @{@"key":@"movistar-laliga2", @"group":@"Movistar Plus+"},
      @{@"key":@"movistar-liga-campeones1", @"group":@"Movistar Plus+"}];
    NSArray *competitionRows = MPGCOperatorRows(stationsByName, nil);
    assert(([[competitionRows valueForKey:@"name"] isEqual:@[@"Primera División", @"Champions League",
      @"Segunda División", @"Otros deportes · Movistar Plus+"]]));
    assert(([competitionRows[0][@"items"] isEqual:@[stationsByName[3], stationsByName[4], stationsByName[0]]]));
    assert([competitionRows[1][@"items"] isEqual:@[stationsByName[5]]]);
    assert([competitionRows[2][@"items"] isEqual:@[stationsByName[1]]]);
    NSArray *filteredRows = MPGCOperatorRows(stationsByName, @"DAZN");
    assert(filteredRows.count == 1 && [filteredRows[0][@"items"] isEqual:@[stationsByName[0]]]);
    assert(!MPGCOperatorRows(stationsByName, @"beIN SPORTS").count);

    NSArray *operators = MPGCOperatorChannels(@[ops, ops]);
    assert(operators.count == 4);
    assert([operators[0][@"name"] hasSuffix:@"FR"] && [operators[1][@"name"] hasSuffix:@"TR"]);
    assert([operators[2][@"name"] isEqual:@"DAZN F1"] && [operators[2][@"aceIDs"] count] == 2);
    NSArray *f1IDs = operators[2][@"aceIDs"];
    assert([operators[2][@"qualities"][f1IDs[0]] isEqual:@"HD"]);
    assert([operators[2][@"qualities"][f1IDs[1]] isEqual:@"SD"]);
    assert([operators[3][@"name"] isEqual:@"M+ Vamos"]);
    assert(![operators[3][@"qualities"] count]);
    assert(!MPGCAceIDs(@[ops], keys).count);

    NSString *draw = @"<tr class=\"cabeceraTabla\"><td>17/12/2026</td></tr>"
      @"<tr><td class=\"hora \"> 19:00 </td><td class=\"local\"><span title=\"Cádiz\"></span></td>"
      @"<td class=\"visitante\"><span title=\"Sporting\"></span></td><li title=\"M+ LALIGA 3 (M167)\"></li></tr>"
      @"<tr><td class=\"hora \"> 19:00 </td><td class=\"local\"><span title=\"Andorra\"></span></td>"
      @"<td class=\"visitante\"><span title=\"Tenerife\"></span></td><li title=\"M+ LALIGA 4 (M168)\"></li></tr>"
      @"<tr><td class=\"hora \"> 13:00 </td><td>Sorteo de octavos</td></tr>";
    NSArray *copa = MPGCCopa([draw dataUsingEncoding:4]);
    assert(copa.count == 2 && [copa[0][@"start"] isEqual:copa[1][@"start"]]);
    assert([MPGCMatchChannels(copa[0], draw).firstObject isEqual:@"movistar-laliga3"]);
    assert([MPGCMatchChannels(copa[1], draw).firstObject isEqual:@"movistar-laliga4"]);
    NSString *list = @"<title>Programación TV de M+ LALIGA 3 jueves 17 de diciembre | Movistar Plus</title>"
      @"<li class=\"title\"> M+ LALIGA 3</li></ul></li><li class=\"time\"> 15:00</li>"
      @"<li class=\"title\">Copa (T26/27): Cádiz - Sporting</li></ul></li><li class=\"time\">18:50</li>";
    NSDate *kick = copa[0][@"start"];
    assert([MPGCListingURL(copa[0]) hasSuffix:@"/mlig2/2026-12-17"]);
    NSDictionary *early = MPGCListing(copa[0], [list dataUsingEncoding:4], [kick dateByAddingTimeInterval:-2400]);
    assert([early[@"empty"] boolValue] && [early[@"from"] timeIntervalSinceDate:kick] == -600);
    assert([MPGCListing(copa[0], [list dataUsingEncoding:4], kick)[@"same"] boolValue]);
    assert(!MPGCListing(copa[1], [list dataUsingEncoding:4], kick));
    NSString *wrong = [list stringByReplacingOccurrencesOfString:@"Cádiz - Sporting" withString:@"Marsella - Celta"];
    assert([MPGCListing(copa[0], [wrong dataUsingEncoding:4], kick)[@"conflict"] boolValue]);
    NSString *freeTV = [draw stringByReplacingOccurrencesOfString:@"M+ LALIGA 3 (M167)" withString:@"La 1"];
    assert([MPGCCopa([freeTV dataUsingEncoding:4])[0][@"broadcastID"] isEqual:@"La1.TV"]);
    assert(!MPGCCopa(nil).count);

    // A provider can return duplicates and partial records. Keep the whole feed accessible even with sparse metadata.
    NSArray *sample = @[
      @{@"id" : @"A",
        @"name" : @"Ámbar",
        @"genres" : @[ @"Drama" ],
        @"rating" : @7,
        @"release" : @"2022"},
      @{@"id" : @"B",
        @"name" : @"Brisa",
        @"genres" : @[ @"Acción" ],
        @"rating" : @8,
        @"release" : @"2023"},
      @{@"id" : @"C",
        @"name" : @"Cielo",
        @"genres" : @[ @"Drama" ],
        @"rating" : @8,
        @"release" : @"2021"},
      @{@"id" : @"D",
        @"name" : @"Día",
        @"genres" : @[]},
      @{@"id" : @"B",
        @"name" : @"Brisa",
        @"genres" : @[ @"Acción" ]}
    ];
    NSArray *rows = MPGCSections(sample, @"Películas", nil, nil, [NSSet setWithObject:@"A"]);
    assert([rows[0][@"items"] count] == 4);
    assert([rows[1][@"items"][0][@"id"] isEqual:@"B"]);
    assert([rows[2][@"name"] containsString:@"Según"]);
    assert([rows[2][@"items"][0][@"id"] isEqual:@"C"]);
    assert([rows[2][@"items"] count] == 2);
    assert(MPGCSections(sample, @"Películas", @"Drama", nil, nil).count == 1);
    assert(MPGCSections(sample, @"Películas", @"Animación", nil, nil).count == 0);
    assert(MPGCFilter(sample, @"ambar", nil, @"Drama").count == 1);
    if (argc > 1) {
      NSString *root = @(argv[1]);
      NSData * (^data)(NSString *) = ^NSData *(NSString *file) {
        return [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:file]];
      };
      NSDate *t = NSDate.date;
      MPGCGuide *live = [MPGCGuide guide:data(@"esguide.gz") at:t];
      live.channels = [MPGCGuide channelsFromM3U:[[NSString alloc] initWithData:data(@"estv.m3u") encoding:4]];
      int on = 0, sport = 0;
      for (NSDictionary *e in [live eventsAt:t])
        if (e[@"live"]) {
          on += [e[@"live"] boolValue];
          sport += [e[@"sport"] boolValue];
        }
      printf("%lu HLS channels, %d current EPG matches, %d sports entries in next 72h\n",
             (unsigned long)live.channels.count, on, sport);
      for (NSString *p in @[ @"nfx", @"dnp", @"hbm", @"atp", @"amp" ])
        for (NSString *t in @[ @"movie", @"series" ]) {
          NSArray *m = MPGCTitles(data([p stringByAppendingString:t]), t);
          assert(m.count > 0);
          NSArray *sections = MPGCSections(m, t, nil, nil, [NSSet set]);
          printf("%s %s %lu titles, %lu shelves\n", p.UTF8String, t.UTF8String, (unsigned long)m.count,
                 (unsigned long)sections.count);
          assert(sections.count >= 4 && sections.count <= 12);
          assert([sections[0][@"items"] count] == [NSSet setWithArray:[m valueForKey:@"id"]].count);
          for (NSDictionary *row in sections) {
            NSArray *ids = [row[@"items"] valueForKey:@"id"];
            assert(ids.count == [NSSet setWithArray:ids].count);
          }
          NSString *genre = [m[0][@"genres"] firstObject];
          if (genre) {
            NSArray *filtered = MPGCSections(m, t, genre, @"Valoración", [NSSet setWithObject:m[0][@"id"]]);
            assert(filtered.count > 0);
            for (NSDictionary *row in filtered)
              for (NSDictionary *it in row[@"items"]) {
                assert([it[@"genres"] containsObject:genre]);
                if ([row[@"name"] containsString:@"Según"])
                  assert(![it[@"id"] isEqual:m[0][@"id"]]);
              }
          }
        }
    }
    puts("MPGC data OK");
  }
}
