#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import "RevenantSKGL.h"
#import "RevenantSpriteKit.h"
#import <OpenGLES/ES2/gl.h>
#import <CoreGraphics/CoreGraphics.h>

static const char *const RevenantSKVertexSource =
    "attribute vec2 aPosition;\n"
    "attribute vec2 aTexCoord;\n"
    "attribute vec4 aColor;\n"
    "uniform vec2 uViewSize;\n"
    "varying vec2 vTexCoord;\n"
    "varying vec4 vColor;\n"
    "void main() {\n"
    "    vec2 shifted = aPosition + vec2(0.000244, 0.000122);\n"
    "    gl_Position = vec4(shifted.x / uViewSize.x * 2.0 - 1.0, shifted.y / uViewSize.y * 2.0 - 1.0, 0.0, 1.0);\n"
    "    vTexCoord = aTexCoord;\n"
    "    vColor = aColor;\n"
    "}\n";

static const char *const RevenantSKFragmentSource =
    "precision mediump float;\n"
    "uniform sampler2D uTexture;\n"
    "varying vec2 vTexCoord;\n"
    "varying vec4 vColor;\n"
    "void main() {\n"
    "    gl_FragColor = texture2D(uTexture, vTexCoord) * vColor;\n"
    "}\n";

static GLuint RevenantSKCompile(GLenum kind, const char *source)
{
    GLuint shader = glCreateShader(kind);
    glShaderSource(shader, 1, &source, NULL);
    glCompileShader(shader);
    GLint status = GL_FALSE;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &status);
    if (status != GL_TRUE) {
        GLchar log[512];
        glGetShaderInfoLog(shader, sizeof(log), NULL, log);
        NSLog(@"SpriteKit: shader failed to compile: %s", log);
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

static void RevenantSKSetBlend(SKBlendMode mode)
{
    switch (mode) {
        case SKBlendModeAlpha:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
            break;
        case SKBlendModeAdd:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_ONE, GL_ONE);
            break;
        case SKBlendModeSubtract:
            glBlendEquation(GL_FUNC_REVERSE_SUBTRACT);
            glBlendFunc(GL_SRC_ALPHA, GL_ONE);
            break;
        case SKBlendModeMultiply:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_DST_COLOR, GL_ZERO);
            break;
        case SKBlendModeMultiplyX2:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_DST_COLOR, GL_SRC_COLOR);
            break;
        case SKBlendModeScreen:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_ONE_MINUS_DST_COLOR, GL_ONE);
            break;
        case SKBlendModeReplace:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_ONE, GL_ZERO);
            break;
        case SKBlendModeMultiplyAlpha:
            glBlendEquation(GL_FUNC_ADD);
            glBlendFunc(GL_DST_COLOR, GL_ONE_MINUS_SRC_ALPHA);
            break;
    }
}

@interface RevenantSKGLTexture : NSObject
@property (nonatomic) GLuint name;
@property (nonatomic) NSUInteger lastUse;
@end

@implementation RevenantSKGLTexture

@synthesize name = _name;
@synthesize lastUse = _lastUse;

@end

static const NSUInteger RevenantSKTextureIdleFrames = 300;
static const NSUInteger RevenantSKTextureSweepFrames = 60;

@implementation RevenantSKGLRenderer {
    GLuint _program;
    GLint _viewSizeLocation;
    GLint _textureLocation;
    GLuint _buffer;
    GLuint _white;
    NSMapTable *_linear;
    NSMapTable *_nearest;
    RevenantSKDrawList _list;
    NSUInteger _frame;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        GLuint vertex = RevenantSKCompile(GL_VERTEX_SHADER, RevenantSKVertexSource);
        GLuint fragment = RevenantSKCompile(GL_FRAGMENT_SHADER, RevenantSKFragmentSource);
        if (vertex == 0 || fragment == 0) {
            return nil;
        }
        _program = glCreateProgram();
        glAttachShader(_program, vertex);
        glAttachShader(_program, fragment);
        glBindAttribLocation(_program, 0, "aPosition");
        glBindAttribLocation(_program, 1, "aTexCoord");
        glBindAttribLocation(_program, 2, "aColor");
        glLinkProgram(_program);
        GLint linked = GL_FALSE;
        glGetProgramiv(_program, GL_LINK_STATUS, &linked);
        glDeleteShader(vertex);
        glDeleteShader(fragment);
        if (linked != GL_TRUE) {
            GLchar log[512];
            glGetProgramInfoLog(_program, sizeof(log), NULL, log);
            NSLog(@"SpriteKit: program failed to link: %s", log);
            return nil;
        }
        _viewSizeLocation = glGetUniformLocation(_program, "uViewSize");
        _textureLocation = glGetUniformLocation(_program, "uTexture");
        glGenBuffers(1, &_buffer);
        glGenTextures(1, &_white);
        glBindTexture(GL_TEXTURE_2D, _white);
        unsigned char white[4] = {255, 255, 255, 255};
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, white);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        _linear = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory valueOptions:NSPointerFunctionsStrongMemory];
        _nearest = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory valueOptions:NSPointerFunctionsStrongMemory];
    }
    return self;
}

- (void)dealloc
{
    RevenantSKDrawListFree(&_list);
    if (_program != 0) {
        glDeleteProgram(_program);
    }
    glDeleteBuffers(1, &_buffer);
    glDeleteTextures(1, &_white);
    for (NSMapTable *cache in @[_linear, _nearest]) {
        for (RevenantSKGLTexture *entry in cache.objectEnumerator) {
            GLuint texture = entry.name;
            glDeleteTextures(1, &texture);
        }
    }
}

- (GLuint)uploadToken:(RevenantSKImageToken *)token
{
    CGImageRef image = token.image;
    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    unsigned char *bytes = calloc(width * height * 4, 1);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    GLuint name = 0;
    glGenTextures(1, &name);
    glBindTexture(GL_TEXTURE_2D, name);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, (GLsizei)width, (GLsizei)height, 0, GL_RGBA, GL_UNSIGNED_BYTE, bytes);
    free(bytes);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    return name;
}

- (GLuint)textureFor:(SKTexture *)texture
{
    if (texture == nil) {
        return _white;
    }
    RevenantSKImageToken *token = RevenantSKTextureToken(texture);
    if (token == nil) {
        return 0;
    }
    BOOL nearest = texture.filteringMode == SKTextureFilteringNearest;
    NSMapTable *cache = nearest ? _nearest : _linear;
    RevenantSKGLTexture *entry = [cache objectForKey:token];
    if (entry != nil) {
        entry.lastUse = _frame;
        return entry.name;
    }
    entry = [[RevenantSKGLTexture alloc] init];
    entry.name = [self uploadToken:token];
    entry.lastUse = _frame;
    GLint filter = nearest ? GL_NEAREST : GL_LINEAR;
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
    [cache setObject:entry forKey:token];
    return entry.name;
}

- (void)retireTextures
{
    if (_frame % RevenantSKTextureSweepFrames != 0) {
        return;
    }
    for (NSMapTable *cache in @[_linear, _nearest]) {
        NSMutableArray *idle = [NSMutableArray array];
        for (RevenantSKImageToken *token in cache.keyEnumerator) {
            RevenantSKGLTexture *entry = [cache objectForKey:token];
            if (_frame - entry.lastUse > RevenantSKTextureIdleFrames) {
                [idle addObject:token];
            }
        }
        for (RevenantSKImageToken *token in idle) {
            RevenantSKGLTexture *entry = [cache objectForKey:token];
            GLuint name = entry.name;
            glDeleteTextures(1, &name);
            [cache removeObjectForKey:token];
        }
    }
}

- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize
{
    if (_program == 0) {
        return NO;
    }
    _frame++;
    RevenantSKDrawListBuild(&_list, scene, viewSize);
    [self retireTextures];
    glUseProgram(_program);
    glUniform2f(_viewSizeLocation, viewSize.width, viewSize.height);
    glUniform1i(_textureLocation, 0);
    glActiveTexture(GL_TEXTURE0);
    glBindBuffer(GL_ARRAY_BUFFER, _buffer);
    glBufferData(GL_ARRAY_BUFFER, _list.vertexCount * sizeof(RevenantSKVertex), _list.vertices, GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(0);
    glEnableVertexAttribArray(1);
    glEnableVertexAttribArray(2);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(RevenantSKVertex), (const void *)offsetof(RevenantSKVertex, x));
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(RevenantSKVertex), (const void *)offsetof(RevenantSKVertex, u));
    glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, GL_TRUE, sizeof(RevenantSKVertex), (const void *)offsetof(RevenantSKVertex, r));
    glEnable(GL_BLEND);
    for (NSUInteger i = 0; i < _list.runCount; i++) {
        RevenantSKRun run = _list.runs[i];
        GLuint texture = [self textureFor:run.texture];
        if (texture == 0) {
            continue;
        }
        glBindTexture(GL_TEXTURE_2D, texture);
        RevenantSKSetBlend(run.blendMode);
        glDrawArrays(GL_TRIANGLES, (GLint)run.first, (GLsizei)run.count);
    }
    glDisable(GL_BLEND);
    glDisableVertexAttribArray(0);
    glDisableVertexAttribArray(1);
    glDisableVertexAttribArray(2);
    return YES;
}

@end
#endif
