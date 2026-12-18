#include "core/AppleBuffer.h"
#import "Bridge.h"
#import "../tvos/LaunchMark.h"

@implementation MPLaunchHost
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.window || CGRectIsEmpty(self.bounds)) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MPFinishIntro(MPIntro(self));
    });
}
@end
#import "../tvos/PlatformArt.h"

UIImage *MPPhoneBadge(NSString *code) {
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    if (cache[code]) return cache[code];
    for (NSDictionary *item in platforms()) {
        if (![item[@"code"] isEqual:code]) continue;
        CGSize size = CGSizeMake(200, 120);
        cache[code] = [[[UIGraphicsImageRenderer alloc] initWithSize:size]
            imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [ink([item[@"bg"] unsignedIntValue]) setFill];
                UIRectFill((CGRect){CGPointZero, size});
                MPDrawPlatform(size, item, ctx.CGContext);
            }];
        return cache[code];
    }
    return nil;
}

#import <mpv/client.h>
#import <mpv/render.h>
#import <mpv/render_gl.h>
#import <GLKit/GLKit.h>
#import <dlfcn.h>

static void *phoneGLProc(void *ctx, const char *name) {
    return dlsym(RTLD_DEFAULT, name);
}

@interface PhoneSurface () <GLKViewDelegate>
@end


// For containers AVKit cannot demux. Only the video surface is rendered by mpv.
@implementation PhoneSurface {
    mpv_handle *_player;
    mpv_render_context *_renderer;
    CADisplayLink *_link;
    BOOL _finished;
    GLKView *_glView;
    BOOL _redraw;
}
// Use the same mpv GPU backend as tvOS for on-demand video. Retain the
// software path for live sessions and devices without a working GL context.
- (BOOL)prepareGPU {
    EAGLContext *context=[[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
    EAGLContext *previous=EAGLContext.currentContext;
    if (!context || ![EAGLContext setCurrentContext:context]) return NO;
    mpv_opengl_init_params gl={phoneGLProc,NULL};
    mpv_render_param options[]={{MPV_RENDER_PARAM_API_TYPE,MPV_RENDER_API_TYPE_OPENGL},
        {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS,&gl},{0}};
    int result=mpv_render_context_create(&_renderer,_player,options);
    if (result>=0) {
        _glView=[[GLKView alloc] initWithFrame:self.bounds context:context];
        _glView.enableSetNeedsDisplay=NO;
        _glView.delegate=self;
        _glView.userInteractionEnabled=NO;
        _glView.contentScaleFactor=2;
        [self addSubview:_glView];
        _redraw=YES;
    }
    [EAGLContext setCurrentContext:previous];
    return result>=0;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_glView && !CGRectEqualToRect(_glView.frame,self.bounds)) {
        _glView.frame=self.bounds;
        _redraw=YES;
    }
}
- (void)glkView:(GLKView *)view drawInRect:(CGRect)rect {
    if (!_renderer || view.drawableWidth<1 || view.drawableHeight<1) return;
    GLint target=0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING,&target);
    mpv_opengl_fbo fbo={target,(int)view.drawableWidth,(int)view.drawableHeight,0};
    int flip=1,block=0;
    mpv_render_param params[]={{MPV_RENDER_PARAM_OPENGL_FBO,&fbo},
        {MPV_RENDER_PARAM_FLIP_Y,&flip},{MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME,&block},{0}};
    mpv_render_context_render(_renderer,params);
    glBindFramebuffer(GL_FRAMEBUFFER,target);
}
- (void)openURL:(NSURL *)url resume:(double)seconds language:(NSString *)lang {
    [self stop];
    _finished = NO;
    _player = mpv_create();
    if (!_player) { _finished = YES; return; }
    mpv_set_option_string(_player,"osd-level","0");
    mpv_set_option_string(_player,"osd-bar","no");
    mpv_set_option_string(_player,"vo","libmpv");
    mpv_set_option_string(_player,"hwdec","videotoolbox-copy");
    mpv_set_option_string(_player,"alang",lang.UTF8String);
    mpv_set_option_string(_player,"keep-open","no");
    mpv_set_option_string(_player,"network-timeout","18");
    if (self.onDemand) {
        mpv_set_option_string(_player,"cache","yes");
        mpv_set_option_string(_player,"demuxer-seekable-cache","yes");
        mpv_set_option_string(_player,"demuxer-readahead-secs",MP_BUFFER_DEFAULT);
        mpv_set_option_string(_player,"cache-secs",MP_BUFFER_DEFAULT);
        mpv_set_option_string(_player,"cache-pause-wait",MP_REFILL_DEFAULT);
    }
    uint64_t cap = MIN(NSProcessInfo.processInfo.physicalMemory / 8, 512ULL << 20);
    mpv_set_option_string(_player,"demuxer-max-bytes",self.onDemand ? @(cap).stringValue.UTF8String : "50331648");
    if (seconds > 0) mpv_set_option_string(_player,"start",@(seconds).stringValue.UTF8String);
    mpv_render_param p[]={{MPV_RENDER_PARAM_API_TYPE, MPV_RENDER_API_TYPE_SW},{0}};
    if (mpv_initialize(_player)<0 || ((!self.onDemand || ![self prepareGPU]) && mpv_render_context_create(&_renderer,_player,p)<0)) {
        _finished=YES; return;
    }
    const char *args[]={"loadfile",url.absoluteString.UTF8String,NULL};
    if (mpv_command_async(_player,0,args)<0) { _finished=YES; return; }
    self.backgroundColor=UIColor.blackColor;
    _link=[CADisplayLink displayLinkWithTarget:self selector:@selector(drawFrame)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)drawFrame {
    for (;;) {
        mpv_event *e=mpv_wait_event(_player,0);
        if (!e || e->event_id==MPV_EVENT_NONE) break;
        if (e->event_id==MPV_EVENT_END_FILE) _finished=YES;
    }
    if (!self.window || self.bounds.size.width<1 || self.bounds.size.height<1) return;
    if (_glView) {
        if (UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) return;
        EAGLContext *previous=EAGLContext.currentContext;
        if (![EAGLContext setCurrentContext:_glView.context]) return;
        if ((mpv_render_context_update(_renderer)&MPV_RENDER_UPDATE_FRAME) || _redraw) {
            _redraw=NO;
            [_glView display];
        }
        [EAGLContext setCurrentContext:previous];
        return;
    }
    if (!(mpv_render_context_update(_renderer)&MPV_RENDER_UPDATE_FRAME)) return;
    int dims[]={MIN(1600,(int)self.bounds.size.width*2),MIN(1600,(int)self.bounds.size.height*2)};
    if (dims[0]<2 || dims[1]<2) return;
    size_t stride=(dims[0]*4+63)&~63;
    CGColorSpaceRef colors=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(NULL,dims[0],dims[1],8,stride,colors,kCGImageAlphaNoneSkipFirst|kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colors);
    if (!ctx) return;
    int block=self.onDemand ? 0 : 1;
    mpv_render_param params[]={{MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME,&block},{MPV_RENDER_PARAM_SW_SIZE,dims},{MPV_RENDER_PARAM_SW_FORMAT,"bgr0"},
      {MPV_RENDER_PARAM_SW_STRIDE,&stride},{MPV_RENDER_PARAM_SW_POINTER,CGBitmapContextGetData(ctx)},{0}};
    if (mpv_render_context_render(_renderer,params)>=0) {
        CGImageRef frame=CGBitmapContextCreateImage(ctx);
        [CATransaction begin];[CATransaction setDisableActions:YES];
        self.layer.contents=(__bridge id)frame;
        [CATransaction commit]; CGImageRelease(frame);
    }
    CGContextRelease(ctx);
}
- (double)number:(NSString *)key {
    if ([key isEqual:@"finished"]) return _finished;
    double v=0;
    if (_player) mpv_get_property(_player,key.UTF8String,MPV_FORMAT_DOUBLE,&v);
    return v;
}
- (NSString *)text:(NSString *)key {
    char *s=_player?mpv_get_property_string(_player,key.UTF8String):NULL;
    NSString *v=s?[NSString stringWithUTF8String:s]:@"";
    if(s)mpv_free(s);
    return v;
}
- (void)command:(NSString *)text { if(_player)mpv_command_string(_player,text.UTF8String); }
- (void)stop {
    [_link invalidate];_link=nil;
    EAGLContext *previous=EAGLContext.currentContext;
    if (_glView) [EAGLContext setCurrentContext:_glView.context];
    if(_renderer)mpv_render_context_free(_renderer);
    if (_glView) {
        _glView.delegate=nil;
        [_glView removeFromSuperview];
        _glView=nil;
        [EAGLContext setCurrentContext:previous];
    }
    _renderer=NULL;
    mpv_handle *old=_player; _player=NULL;
    if(old)dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{mpv_terminate_destroy(old);});
}
@end
