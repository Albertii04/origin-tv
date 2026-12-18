#import <Foundation/Foundation.h>

@interface MPGCGuide : NSObject <NSXMLParserDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> *channels;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray *> *schedule;
+ (NSArray *)channelsFromM3U:(NSString *)list;
+ (instancetype)guide:(NSData *)xml at:(NSDate *)date;
- (NSArray *)eventsAt:(NSDate *)now;
@end

NSArray *MPGCTitles(NSData *data, NSString *kind);
NSArray *MPGCFilter(NSArray *items, NSString *query, NSString *kind, NSString *genre);
long long MPGCVariant(NSData *data);
NSArray *MPGCSections(NSArray *items, NSString *format, NSString *genre, NSString *order, NSSet *history);

// 0 LaLiga, 1 UEFA, 2 Sport HD schedule.
NSArray *MPGCFixtures(NSData *data, int provider);
NSArray *MPGCCopa(NSData *data);
NSArray *MPGCUpcoming(NSArray *liga, NSArray *uefa, NSArray *fallback, NSDate *now);
NSArray *MPGCMatchChannels(NSDictionary *game, NSString *html);
NSArray *MPGCAceIDs(NSArray *lists, NSArray *keys);

NSTimeInterval MPGCFixtureDuration(NSDictionary *game);
NSArray *MPGCSportsRows(NSArray *events, NSArray *channels, NSArray *schedule, NSDate *now);
NSArray *MPGCOperatorChannels(NSArray *lists);
NSArray *MPGCOperatorRows(NSArray *channels, NSString *group);

NSArray *MPGCScoreboard(NSData *data, NSString *sport);
NSArray *MPGCVerifiedGames(NSArray *schedule, NSArray *scores);
NSArray *MPGCSportsHighlights(NSArray *rows);
NSArray *MPGCLiveBroadcasts(NSArray *events, NSArray *operators, NSArray *scores, NSDate *now);
NSArray *MPGCStationGuide(NSData *data, NSString *kind);
NSArray *MPGCExtraGames(NSArray *listings, NSArray *scores, NSArray *known, NSArray *stations);
NSString *MPGCListingURL(NSDictionary *game);
NSDictionary *MPGCListing(NSDictionary *game, NSData *data, NSDate *now);

// Session-local ordering. Identifiers and outcomes never leave memory.
@interface MPGCLiveRecovery : NSObject
- (NSMutableArray *)automaticQueue:(NSArray *)ids now:(double)now;
- (void)record:(NSString *)cid playing:(BOOL)playing now:(double)now;
- (BOOL)retry:(NSString *)cid afterPlayback:(double)seconds queue:(NSMutableArray *)queue;
- (void)reset;
@end
