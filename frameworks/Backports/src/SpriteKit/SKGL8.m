#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import "RevenantSKGL.h"
#import "RevenantSpriteKit.h"
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <CoreGraphics/CoreGraphics.h>

static const char *const RevenantSKVertexSource =
    "attribute vec2 aPosition;\n"
    "attribute vec2 aTexCoord;\n"
    "attribute vec4 aColor;\n"
    "uniform vec2 uViewSize;\n"
    "uniform vec2 uTileOffset;\n"
    "uniform vec2 uTileScale;\n"
    "varying vec2 vTexCoord;\n"
    "varying vec4 vColor;\n"
    "void main() {\n"
    "    vec2 shifted = aPosition + vec2(0.000244, 0.000122);\n"
    "    gl_Position = vec4(shifted.x / uViewSize.x * 2.0 - 1.0, shifted.y / uViewSize.y * 2.0 - 1.0, 0.0, 1.0);\n"
    "    vTexCoord = (aTexCoord - uTileOffset) * uTileScale;\n"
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
@property (nonatomic, strong) NSMutableData *names;
@property (nonatomic) NSUInteger lastUse;
@end

@implementation RevenantSKGLTexture

@synthesize names = _names;
@synthesize lastUse = _lastUse;

@end

static const NSUInteger RevenantSKTextureIdleFrames = 300;
static const NSUInteger RevenantSKTextureSweepFrames = 60;

static CGImageRef RevenantSKRunImage(RevenantSKRun run)
{
    return run.texture != nil ? RevenantSKTextureImage(run.texture) : NULL;
}

@implementation RevenantSKGLRenderer {
    EAGLContext *_context;
    GLuint _program;
    GLint _viewSizeLocation;
    GLint _textureLocation;
    GLint _tileOffsetLocation;
    GLint _tileScaleLocation;
    GLuint _buffer;
    GLuint _white;
    NSUInteger _maximumTexture;
    NSMapTable *_linear;
    NSMapTable *_nearest;
    RevenantSKDrawList _list;
    NSUInteger _frame;
    GLfloat _tileOffset[2];
    GLfloat _tileScale[2];
    BOOL _tileKnown;
    GLuint _boundTexture;
}

- (instancetype)initWithContext:(EAGLContext *)context
{
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _linear = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory valueOptions:NSPointerFunctionsStrongMemory];
    _nearest = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory valueOptions:NSPointerFunctionsStrongMemory];
    if (context == nil) {
        return nil;
    }
    _context = context;
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:_context];
    GLuint vertex = RevenantSKCompile(GL_VERTEX_SHADER, RevenantSKVertexSource);
    GLuint fragment = RevenantSKCompile(GL_FRAGMENT_SHADER, RevenantSKFragmentSource);
    BOOL linked = NO;
    if (vertex != 0 && fragment != 0) {
        _program = glCreateProgram();
        glAttachShader(_program, vertex);
        glAttachShader(_program, fragment);
        glBindAttribLocation(_program, 0, "aPosition");
        glBindAttribLocation(_program, 1, "aTexCoord");
        glBindAttribLocation(_program, 2, "aColor");
        glLinkProgram(_program);
        GLint status = GL_FALSE;
        glGetProgramiv(_program, GL_LINK_STATUS, &status);
        linked = status == GL_TRUE;
        if (!linked) {
            GLchar log[512];
            glGetProgramInfoLog(_program, sizeof(log), NULL, log);
            NSLog(@"SpriteKit: program failed to link: %s", log);
        }
    }
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    if (linked) {
        GLint maximum = 0;
        glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maximum);
        _maximumTexture = (NSUInteger)maximum;
        _viewSizeLocation = glGetUniformLocation(_program, "uViewSize");
        _textureLocation = glGetUniformLocation(_program, "uTexture");
        _tileOffsetLocation = glGetUniformLocation(_program, "uTileOffset");
        _tileScaleLocation = glGetUniformLocation(_program, "uTileScale");
        glGenBuffers(1, &_buffer);
        glGenTextures(1, &_white);
        glBindTexture(GL_TEXTURE_2D, _white);
        unsigned char white[4] = {255, 255, 255, 255};
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, white);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    }
    [EAGLContext setCurrentContext:previous];
    return linked ? self : nil;
}

- (void)deleteEntry:(RevenantSKGLTexture *)entry
{
    GLuint *names = entry.names.mutableBytes;
    glDeleteTextures((GLsizei)(entry.names.length / sizeof(GLuint)), names);
}

- (void)dealloc
{
    RevenantSKDrawListFree(&_list);
    if (_context == nil) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:_context];
    if (_program != 0) {
        glDeleteProgram(_program);
    }
    glDeleteBuffers(1, &_buffer);
    glDeleteTextures(1, &_white);
    for (NSMapTable *cache in @[_linear, _nearest]) {
        for (RevenantSKGLTexture *entry in cache.objectEnumerator) {
            [self deleteEntry:entry];
        }
    }
    [EAGLContext setCurrentContext:previous];
}

- (RevenantSKGLTexture *)uploadToken:(RevenantSKImageToken *)token nearest:(BOOL)nearest
{
    CGImageRef image = token.image;
    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    _boundTexture = 0;
    NSUInteger count = RevenantSKTileCount(width, height, _maximumTexture);
    RevenantSKGLTexture *entry = [[RevenantSKGLTexture alloc] init];
    entry.names = [NSMutableData dataWithLength:count * sizeof(GLuint)];
    GLuint *names = entry.names.mutableBytes;
    GLint filter = nearest ? GL_NEAREST : GL_LINEAR;
    for (NSUInteger index = 0; index < count; index++) {
        RevenantSKTile tile = RevenantSKTileFor(width, height, _maximumTexture, index);
        size_t extentWidth = tile.extentX1 - tile.extentX0;
        size_t extentHeight = tile.extentY1 - tile.extentY0;
        CGImageRef part = CGImageCreateWithImageInRect(image, CGRectMake(tile.extentX0, tile.extentY0, extentWidth, extentHeight));
        unsigned char *bytes = calloc(extentWidth * extentHeight * 4, 1);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = bytes != NULL && part != NULL ? CGBitmapContextCreate(bytes, extentWidth, extentHeight, 8, extentWidth * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault) : NULL;
        CGColorSpaceRelease(space);
        if (context == NULL) {
            NSLog(@"SpriteKit: no memory for a %zu by %zu texture tile", extentWidth, extentHeight);
            free(bytes);
            CGImageRelease(part);
            [self deleteEntry:entry];
            return nil;
        }
        CGContextDrawImage(context, CGRectMake(0, 0, extentWidth, extentHeight), part);
        CGContextRelease(context);
        CGImageRelease(part);
        glGenTextures(1, &names[index]);
        glBindTexture(GL_TEXTURE_2D, names[index]);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, (GLsizei)extentWidth, (GLsizei)extentHeight, 0, GL_RGBA, GL_UNSIGNED_BYTE, bytes);
        free(bytes);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    }
    return entry;
}

- (GLuint)textureForRun:(RevenantSKRun)run
{
    if (run.texture == nil) {
        return _white;
    }
    RevenantSKImageToken *token = RevenantSKTextureToken(run.texture);
    if (token == nil || token.image == NULL) {
        return 0;
    }
    BOOL nearest = run.texture.filteringMode == SKTextureFilteringNearest;
    NSMapTable *cache = nearest ? _nearest : _linear;
    RevenantSKGLTexture *entry = [cache objectForKey:token];
    if (entry == nil) {
        entry = [self uploadToken:token nearest:nearest];
        if (entry == nil) {
            return 0;
        }
        [cache setObject:entry forKey:token];
    }
    entry.lastUse = _frame;
    const GLuint *names = entry.names.bytes;
    return names[run.tile];
}

- (void)setTileForRun:(RevenantSKRun)run
{
    GLfloat offset[2] = {0, 0};
    GLfloat scale[2] = {1, 1};
    CGImageRef image = RevenantSKRunImage(run);
    if (image != NULL) {
        size_t width = CGImageGetWidth(image);
        size_t height = CGImageGetHeight(image);
        RevenantSKTile tile = RevenantSKTileFor(width, height, _maximumTexture, run.tile);
        offset[0] = (GLfloat)tile.extentX0 / width;
        offset[1] = (GLfloat)tile.extentY0 / height;
        scale[0] = (GLfloat)width / (tile.extentX1 - tile.extentX0);
        scale[1] = (GLfloat)height / (tile.extentY1 - tile.extentY0);
    }
    if (!_tileKnown || offset[0] != _tileOffset[0] || offset[1] != _tileOffset[1]) {
        glUniform2f(_tileOffsetLocation, offset[0], offset[1]);
        _tileOffset[0] = offset[0];
        _tileOffset[1] = offset[1];
    }
    if (!_tileKnown || scale[0] != _tileScale[0] || scale[1] != _tileScale[1]) {
        glUniform2f(_tileScaleLocation, scale[0], scale[1]);
        _tileScale[0] = scale[0];
        _tileScale[1] = scale[1];
    }
    _tileKnown = YES;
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
            [self deleteEntry:[cache objectForKey:token]];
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
    RevenantSKDrawListBuild(&_list, scene, viewSize, _maximumTexture);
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
    _tileKnown = NO;
    _boundTexture = 0;
    NSInteger blendMode = -1;
    for (NSUInteger i = 0; i < _list.runCount; i++) {
        RevenantSKRun run = _list.runs[i];
        GLuint texture = [self textureForRun:run];
        if (texture == 0) {
            continue;
        }
        if (texture != _boundTexture) {
            glBindTexture(GL_TEXTURE_2D, texture);
            _boundTexture = texture;
        }
        [self setTileForRun:run];
        if (run.blendMode != blendMode) {
            RevenantSKSetBlend(run.blendMode);
            blendMode = run.blendMode;
        }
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
