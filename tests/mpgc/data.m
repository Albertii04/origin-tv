#import "MPGCData.h"
#include <assert.h>
int main(int argc, char **argv) {
  @autoreleasepool {
    NSArray *c = [MPGCGuide
        channelsFromM3U:
            @"#EXTM3U\n#EXTINF:-1 tvg-id=\"1\" group-title=\"Deportivos\",Uno\nhttps://test.invalid/a.m3u8\n#EXTINF:-1 "
            @"tvg-id=\"1\",Uno\nhttps://test.invalid/b.m3u8\n"];
    assert(c.count == 1 && [c[0][@"sources"] count] == 2);
    assert(!MPGCVariant([@"<html>no</html>" dataUsingEncoding:4]));
    assert(MPGCVariant([@"#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=2000000\na\n" dataUsingEncoding:4]) == 2000000);
    NSDate *now = [NSDate dateWithTimeIntervalSince1970:0];
    MPGCGuide *g = [MPGCGuide guide:[@"<tv><programme channel='1' start='19700101000000 +0000' stop='19700101010000 "
                                     @"+0000'><title>Fútbol</title></programme></tv>" dataUsingEncoding:4]
                                 at:now];
    g.channels = c;
    NSArray *a = [g eventsAt:now];
    assert([a[0][@"live"] boolValue] && [a[0][@"sport"] boolValue]);
    assert([MPGCFilter(a, @"futbol", @"tv", nil) count] == 1);
    assert(![g eventsAt:[NSDate dateWithTimeIntervalSince1970:3600]][0][@"live"]);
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
      printf("%lu HLS channels, %d current EPG matches, %d sports entries in next 24h\n",
             (unsigned long)live.channels.count, on, sport);
      for (NSString *p in @[ @"nfx", @"dnp", @"hbm", @"atp", @"amp" ])
        for (NSString *t in @[ @"movie", @"series" ]) {
          NSArray *m = MPGCTitles(data([p stringByAppendingString:t]), t);
          assert(m.count > 0);
        }
    }
    puts("MPGC data OK");
  }
}
