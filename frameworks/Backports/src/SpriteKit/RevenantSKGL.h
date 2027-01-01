#ifndef RevenantSKGL_h
#define RevenantSKGL_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKDraw.h"

@interface RevenantSKGLRenderer : NSObject
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

#endif
