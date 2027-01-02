#if TARGET_OS_IPHONE
#import "RevenantSpriteKit.h"
#import "RevenantSKActions.h"
#import "RevenantSKPhysics.h"
#import "RevenantSKGL.h"
#import <SpriteKit/SpriteKit.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/EAGLDrawable.h>
#import <OpenGLES/ES2/gl.h>
#include <objc/message.h>

@implementation SKView {
    SKScene *_scene;
    BOOL _paused;
    BOOL _showsFPS;
    BOOL _showsDrawCount;
    BOOL _showsNodeCount;
    BOOL _asynchronous;
    BOOL _ignoresSiblingOrder;
    NSInteger _frameInterval;
    EAGLContext *_context;
    GLuint _framebuffer;
    GLuint _renderbuffer;
    CADisplayLink *_displayLink;
    RevenantSKGLRenderer *_renderer;
    BOOL _explicitScale;
    BOOL _suspended;
}

@synthesize paused = _paused;
@synthesize showsFPS = _showsFPS;
@synthesize showsDrawCount = _showsDrawCount;
@synthesize showsNodeCount = _showsNodeCount;
@synthesize asynchronous = _asynchronous;
@synthesize ignoresSiblingOrder = _ignoresSiblingOrder;

+ (Class)layerClass
{
    return [CAEAGLLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        [self revenant_setUp];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        [self revenant_setUp];
    }
    return self;
}

- (void)revenant_setUp
{
    CAEAGLLayer *layer = (CAEAGLLayer *)self.layer;
    layer.opaque = YES;
    layer.drawableProperties = @{
        kEAGLDrawablePropertyRetainedBacking: @NO,
        kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8,
    };
    _context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    _frameInterval = 1;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(revenant_suspend:) name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(revenant_suspend:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(revenant_resume:) name:UIApplicationWillEnterForegroundNotification object:nil];
    [center addObserver:self selector:@selector(revenant_resume:) name:UIApplicationDidBecomeActiveNotification object:nil];
    _explicitScale = NO;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_displayLink invalidate];
    _displayLink = nil;
    if (_context != nil && _framebuffer != 0) {
        EAGLContext *previous = [EAGLContext currentContext];
        [EAGLContext setCurrentContext:_context];
        _renderer = nil;
        glDeleteRenderbuffers(1, &_renderbuffer);
        glDeleteFramebuffers(1, &_framebuffer);
        [EAGLContext setCurrentContext:previous];
    }
}

- (void)setContentScaleFactor:(CGFloat)contentScaleFactor
{
    _explicitScale = YES;
    [self revenant_applyScale:contentScaleFactor];
}

- (void)revenant_applyScale:(CGFloat)scale
{
    [super setContentScaleFactor:scale];
    self.layer.contentsScale = scale;
    [self revenant_makeBuffers];
}

- (void)revenant_followScreen
{
    if (_explicitScale || self.window == nil) {
        return;
    }
    CGFloat scale = self.window.screen.scale;
    if (self.contentScaleFactor != scale) {
        [self revenant_applyScale:scale];
    }
}

- (void)revenant_makeBuffers
{
    if (_context == nil || CGRectIsEmpty(self.bounds)) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:_context];
    if (_framebuffer == 0) {
        glGenFramebuffers(1, &_framebuffer);
        glGenRenderbuffers(1, &_renderbuffer);
        glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);
        glBindRenderbuffer(GL_RENDERBUFFER, _renderbuffer);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, _renderbuffer);
    }
    glBindRenderbuffer(GL_RENDERBUFFER, _renderbuffer);
    [_context renderbufferStorage:GL_RENDERBUFFER fromDrawable:(CAEAGLLayer *)self.layer];
    [EAGLContext setCurrentContext:previous];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self revenant_followScreen];
    [self revenant_makeBuffers];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    [self revenant_followScreen];
    [self revenant_makeBuffers];
    if (self.window != nil) {
        [self revenant_startDisplayLink];
    } else {
        [self revenant_stopDisplayLink];
    }
}

- (void)revenant_startDisplayLink
{
    if (_displayLink != nil || self.window == nil || _suspended) {
        return;
    }
    _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(revenant_frame:)];
    _displayLink.frameInterval = _frameInterval;
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)revenant_stopDisplayLink
{
    [_displayLink invalidate];
    _displayLink = nil;
}

- (void)revenant_suspend:(NSNotification *)notification
{
    if (_suspended) {
        return;
    }
    _suspended = YES;
    [self revenant_stopDisplayLink];
    if (_context != nil && _framebuffer != 0) {
        EAGLContext *previous = [EAGLContext currentContext];
        [EAGLContext setCurrentContext:_context];
        glFinish();
        [EAGLContext setCurrentContext:previous];
    }
}

- (void)revenant_resume:(NSNotification *)notification
{
    if (!_suspended) {
        return;
    }
    _suspended = NO;
    [self revenant_startDisplayLink];
}

- (void)setFrameInterval:(NSInteger)frameInterval
{
    _frameInterval = frameInterval;
    _displayLink.frameInterval = frameInterval;
}

- (NSInteger)frameInterval
{
    return _frameInterval;
}

- (SKScene *)scene
{
    return _scene;
}

- (void)presentScene:(SKScene *)scene
{
    SKScene *previous = _scene;
    [previous willMoveFromView:self];
    [previous revenant_setView:nil];
    _scene = scene;
    [scene revenant_setView:self];
    [scene didMoveToView:self];
}

- (void)revenant_frame:(CADisplayLink *)link
{
    SKScene *scene = _scene;
    if (scene != nil && !_paused) {
        [self revenant_stepScene:scene time:link.timestamp];
    }
    [self revenant_draw];
}

- (void)revenant_stepScene:(SKScene *)scene time:(NSTimeInterval)time
{
    [scene update:time];
    if ([scene respondsToSelector:@selector(delegate)] && [scene.delegate respondsToSelector:@selector(update:forScene:)]) {
        [scene.delegate update:time forScene:scene];
    }
    RevenantSKStepActions(scene, time);
    [scene didEvaluateActions];
    if ([scene respondsToSelector:@selector(delegate)] && [scene.delegate respondsToSelector:@selector(didEvaluateActionsForScene:)]) {
        [scene.delegate didEvaluateActionsForScene:scene];
    }
    RevenantSKStepPhysics(scene);
    [scene didSimulatePhysics];
    if ([scene respondsToSelector:@selector(delegate)] && [scene.delegate respondsToSelector:@selector(didSimulatePhysicsForScene:)]) {
        [scene.delegate didSimulatePhysicsForScene:scene];
    }
    [scene revenant_applyConstraintsInTree];
    if ([scene respondsToSelector:@selector(didApplyConstraints)]) {
        [scene didApplyConstraints];
        if ([scene respondsToSelector:@selector(delegate)] && [scene.delegate respondsToSelector:@selector(didApplyConstraintsForScene:)]) {
            [scene.delegate didApplyConstraintsForScene:scene];
        }
    }
    if ([scene respondsToSelector:@selector(didFinishUpdate)]) {
        [scene didFinishUpdate];
        if ([scene respondsToSelector:@selector(delegate)] && [scene.delegate respondsToSelector:@selector(didFinishUpdateForScene:)]) {
            [scene.delegate didFinishUpdateForScene:scene];
        }
    }
}

- (void)revenant_draw
{
    if (_context == nil || _framebuffer == 0) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:_context];
    glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);
    GLint width = 0;
    GLint height = 0;
    glBindRenderbuffer(GL_RENDERBUFFER, _renderbuffer);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &width);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &height);
    glViewport(0, 0, width, height);
    CGFloat red = 0;
    CGFloat green = 0;
    CGFloat blue = 0;
    CGFloat alpha = 1;
    UIColor *background = _scene.backgroundColor;
    if (background != nil && ![background getRed:&red green:&green blue:&blue alpha:&alpha]) {
        red = green = blue = 0;
        alpha = 1;
    }
    glClearColor(red, green, blue, alpha);
    glClear(GL_COLOR_BUFFER_BIT);
    if (_scene != nil) {
        if (_renderer == nil) {
            _renderer = [[RevenantSKGLRenderer alloc] initWithContext:_context];
        }
        if (_scene.scaleMode == SKSceneScaleModeResizeFill) {
            _scene.size = self.bounds.size;
        }
        [_renderer drawScene:_scene viewSize:CGSizeMake(width, height)];
    }
    glBindRenderbuffer(GL_RENDERBUFFER, _renderbuffer);
    [_context presentRenderbuffer:GL_RENDERBUFFER];
    [EAGLContext setCurrentContext:previous];
}

@end
#endif
