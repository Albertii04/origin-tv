#pragma once
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

// This cover never owns focus or audio. The catalogue can load underneath it.
@interface MPIntroCover : UIView
@property(nonatomic, strong) AVPlayerLayer *video;
@property(nonatomic, strong) UIImageView *still;
@property(nonatomic) BOOL ready, ended, leaving;
@end

@implementation MPIntroCover
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.video.frame=self.bounds;
    self.still.frame=self.bounds;
    [CATransaction commit];
}
- (void)leaveIfReady {
    if (!self.ready || !self.ended || self.leaving) return;
    self.leaving=YES;
    [UIView animateWithDuration:.25 delay:0
                       options:UIViewAnimationOptionCurveEaseOut|UIViewAnimationOptionAllowUserInteraction
                    animations:^{ self.alpha=0; }
                    completion:^(BOOL done){
        [self.video.player pause];
        self.video.player=nil;
        [self removeFromSuperview];
    }];
}
- (void)finished:(NSNotification *)notification {
    self.ended=YES;
    self.still.hidden=NO;
    self.video.hidden=YES;
    [self leaveIfReady];
}
- (void)start {
    self.backgroundColor=UIColor.blackColor;
    self.userInteractionEnabled=NO;
    self.accessibilityElementsHidden=YES;
    self.layer.zPosition=10000;
    self.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.still=[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Intro.png"]];
    self.still.contentMode=UIViewContentModeScaleAspectFit;
    self.still.frame=self.bounds;
    [self addSubview:self.still];
    NSURL *url=[NSBundle.mainBundle URLForResource:@"Intro" withExtension:@"mp4"];
    BOOL animate=url && !UIAccessibilityIsReduceMotionEnabled();
    if (animate) {
        AVPlayer *player=[AVPlayer playerWithURL:url];
        player.muted=YES;
        player.allowsExternalPlayback=NO;
        player.actionAtItemEnd=AVPlayerActionAtItemEndPause;
        self.video=[AVPlayerLayer playerLayerWithPlayer:player];
        self.video.frame=self.bounds;
        self.video.videoGravity=AVLayerVideoGravityResizeAspect;
        self.still.hidden=YES;
        [self.layer addSublayer:self.video];
        for (NSString *name in @[AVPlayerItemDidPlayToEndTimeNotification,AVPlayerItemFailedToPlayToEndTimeNotification])
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(finished:) name:name object:player.currentItem];
        [player play];
    }
    // A failed decode or a background transition must never strand the user.
    __weak MPIntroCover *weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((animate ? 3.0 : .50)*NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [weakSelf finished:nil]; });
}
@end

static MPIntroCover *MPIntro(UIView *host) {
    MPIntroCover *cover=[[MPIntroCover alloc] initWithFrame:host.bounds];
    [host addSubview:cover];
    [cover start];
    return cover;
}
static void MPFinishIntro(MPIntroCover *cover) {
    cover.ready=YES;
    [cover leaveIfReady];
}
