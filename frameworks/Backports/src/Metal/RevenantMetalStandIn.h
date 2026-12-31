#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>

BOOL RevenantMetalStandInStorage(NSUInteger channels, NSUInteger channelBytes, NSUInteger width, NSUInteger height);
BOOL RevenantMetalStandInLoad(EAGLContext *context, GLuint renderbuffer, GLuint texture, NSUInteger level, NSUInteger levels, NSUInteger width, NSUInteger height);
void RevenantMetalStandInDrop(void);
