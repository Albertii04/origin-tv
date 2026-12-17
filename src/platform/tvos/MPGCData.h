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
