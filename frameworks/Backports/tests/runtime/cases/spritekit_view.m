#import "../app/revenant_check.h"
#import <OpenGLES/EAGL.h>
#import <OpenGLES/EAGLDrawable.h>
#import <OpenGLES/ES2/gl.h>
#import <QuartzCore/QuartzCore.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface RevenantViewCaseScene : SKScene
@property (nonatomic) NSUInteger steps;
@end

@implementation RevenantViewCaseScene
- (void)update:(NSTimeInterval)currentTime
{
    self.steps++;
}
@end

static void revenant_spin(NSTimeInterval seconds)
{
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, seconds, false);
}

static id revenant_object_ivar(id object, const char *name)
{
    Ivar ivar = class_getInstanceVariable([object class], name);
    return ivar != NULL ? object_getIvar(object, ivar) : nil;
}

static GLuint revenant_gl_ivar(id object, const char *name)
{
    Ivar ivar = class_getInstanceVariable([object class], name);
    if (ivar == NULL) {
        return 0;
    }
    return *(GLuint *)((char *)(__bridge void *)object + ivar_getOffset(ivar));
}

static BOOL revenant_verdict(BOOL ok, BOOL flip)
{
    return ok != flip;
}

REVENANT_CASE(spritekit_view)
{
    BOOL flip = (BOOL)negative;
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    SKView *view = [[SKView alloc] initWithFrame:window.bounds];
    CGFloat defaultScale = view.contentScaleFactor;
    printf("SPRITEKIT_VIEW default contentScaleFactor before a window %g\n", defaultScale);
    [window addSubview:view];
    [window makeKeyAndVisible];
    RevenantViewCaseScene *scene = [RevenantViewCaseScene sceneWithSize:CGSizeMake(320, 480)];
    scene.scaleMode = SKSceneScaleModeResizeFill;
    [view presentScene:scene];
    revenant_spin(0.5);
    NSUInteger stepped = scene.steps;
    revenant_expect_true(@"the display link steps the scene in a window", revenant_verdict(stepped > 0, flip),
                         [NSString stringWithFormat:@"%lu steps", (unsigned long)stepped]);

    CGFloat screen = window.screen.scale;
    revenant_expect_true(@"the view draws at the screen's scale", revenant_verdict(fabs(view.contentScaleFactor - screen) < 0.001 && fabs(view.layer.contentsScale - screen) < 0.001, flip),
                         [NSString stringWithFormat:@"view %g layer %g screen %g", view.contentScaleFactor, view.layer.contentsScale, screen]);

    EAGLContext *context = revenant_object_ivar(view, "_context");
    GLuint renderbuffer = revenant_gl_ivar(view, "_renderbuffer");
    GLuint framebuffer = revenant_gl_ivar(view, "_framebuffer");
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:context];
    GLint width = 0, height = 0;
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &width);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &height);
    [EAGLContext setCurrentContext:previous];
    CGFloat wantWidth = view.bounds.size.width * screen, wantHeight = view.bounds.size.height * screen;
    revenant_expect_true(@"the renderbuffer has the view's size in pixels", revenant_verdict(width == wantWidth && height == wantHeight, flip),
                         [NSString stringWithFormat:@"%d by %d, want %g by %g", width, height, wantWidth, wantHeight]);

    view.contentScaleFactor = 1;
    revenant_spin(0.1);
    CGFloat layerScale = view.layer.contentsScale;
    revenant_expect_true(@"a new contentScaleFactor is the layer's contentsScale", revenant_verdict(fabs(layerScale - 1) < 0.001, flip),
                         [NSString stringWithFormat:@"layer %g after setting 1", layerScale]);
    view.contentScaleFactor = screen;
    revenant_spin(0.1);

    EAGLContext *mine = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    [EAGLContext setCurrentContext:mine];
    revenant_spin(0.3);
    EAGLContext *after = [EAGLContext currentContext];
    revenant_expect_true(@"a frame leaves the application's context current", revenant_verdict(after == mine, flip),
                         after == context ? @"the view's context is current" : @"another context is current");
    [EAGLContext setCurrentContext:nil];

    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    NSUInteger beforeBackground = scene.steps;
    revenant_spin(0.5);
    NSUInteger inBackground = scene.steps;
    revenant_expect_true(@"the view stops drawing when the application resigns active", revenant_verdict(inBackground == beforeBackground, flip),
                         [NSString stringWithFormat:@"%lu steps after resigning", (unsigned long)(inBackground - beforeBackground)]);
    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    revenant_spin(0.5);
    revenant_expect_true(@"the view resumes the scene when the application is active again", revenant_verdict(scene.steps > inBackground, flip),
                         [NSString stringWithFormat:@"%lu steps after activation", (unsigned long)(scene.steps - inBackground)]);

    [view removeFromSuperview];
    view = nil;
    revenant_spin(0.1);
    [EAGLContext setCurrentContext:context];
    GLboolean stillFramebuffer = glIsFramebuffer(framebuffer);
    GLboolean stillRenderbuffer = glIsRenderbuffer(renderbuffer);
    [EAGLContext setCurrentContext:nil];
    revenant_expect_true(@"the view deletes its framebuffer and renderbuffer", revenant_verdict(stillFramebuffer == GL_FALSE && stillRenderbuffer == GL_FALSE, flip),
                         [NSString stringWithFormat:@"framebuffer %d renderbuffer %d still exist", stillFramebuffer, stillRenderbuffer]);
    window.hidden = YES;
}
