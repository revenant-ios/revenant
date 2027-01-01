#ifndef RevenantSKGL_h
#define RevenantSKGL_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKDraw.h"

@class EAGLContext;

@interface RevenantSKGLRenderer : NSObject
- (instancetype)initWithContext:(EAGLContext *)context;
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

#endif
