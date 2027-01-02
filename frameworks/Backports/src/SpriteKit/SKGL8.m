#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import "RevenantSKGL.h"
#import "RevenantSpriteKit.h"
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <CoreGraphics/CoreGraphics.h>
#include <string.h>

static const char *const RevenantSKVertexSource =
    "attribute vec2 aPosition;\n"
    "attribute vec2 aTexCoord;\n"
    "attribute vec4 aColor;\n"
    "uniform vec2 uViewSize;\n"
    "uniform vec2 uOrigin;\n"
    "uniform vec2 uTileOffset;\n"
    "uniform vec2 uTileScale;\n"
    "varying vec2 vTexCoord;\n"
    "varying vec4 vColor;\n"
    "void main() {\n"
    "    vec2 shifted = aPosition - uOrigin + vec2(0.000244, 0.000122);\n"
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

static const char *const RevenantSKCompositeFragmentSource =
    "precision mediump float;\n"
    "uniform sampler2D uTexture;\n"
    "uniform sampler2D uMask;\n"
    "varying vec2 vTexCoord;\n"
    "void main() {\n"
    "    if (texture2D(uMask, vTexCoord).a <= 0.05) {\n"
    "        discard;\n"
    "    }\n"
    "    gl_FragColor = texture2D(uTexture, vTexCoord);\n"
    "}\n";

static const char *const RevenantSKMaskFragmentSource =
    "precision mediump float;\n"
    "uniform sampler2D uTexture;\n"
    "varying vec2 vTexCoord;\n"
    "varying vec4 vColor;\n"
    "void main() {\n"
    "    vec4 color = texture2D(uTexture, vTexCoord) * vColor;\n"
    "    if (color.a <= 0.05) {\n"
    "        discard;\n"
    "    }\n"
    "    gl_FragColor = color;\n"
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

static GLuint RevenantSKLinkProgram(const char *fragmentSource)
{
    GLuint vertex = RevenantSKCompile(GL_VERTEX_SHADER, RevenantSKVertexSource);
    GLuint fragment = RevenantSKCompile(GL_FRAGMENT_SHADER, fragmentSource);
    GLuint program = 0;
    if (vertex != 0 && fragment != 0) {
        program = glCreateProgram();
        glAttachShader(program, vertex);
        glAttachShader(program, fragment);
        glBindAttribLocation(program, 0, "aPosition");
        glBindAttribLocation(program, 1, "aTexCoord");
        glBindAttribLocation(program, 2, "aColor");
        glLinkProgram(program);
        GLint status = GL_FALSE;
        glGetProgramiv(program, GL_LINK_STATUS, &status);
        if (status != GL_TRUE) {
            GLchar log[512];
            glGetProgramInfoLog(program, sizeof(log), NULL, log);
            NSLog(@"SpriteKit: program failed to link: %s", log);
            glDeleteProgram(program);
            program = 0;
        }
    }
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    return program;
}

static GLint RevenantSKAttachmentType(GLenum attachment)
{
    GLint type = -1;
    while (glGetError() != GL_NO_ERROR) {
    }
    glGetFramebufferAttachmentParameteriv(GL_FRAMEBUFFER, attachment, GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE, &type);
    if (glGetError() != GL_NO_ERROR) {
        return -1;
    }
    return type;
}

static GLint RevenantSKStencilBits(void)
{
    if (RevenantSKAttachmentType(GL_STENCIL_ATTACHMENT) != GL_RENDERBUFFER) {
        return 0;
    }
    GLint name = 0, bits = 0;
    glGetFramebufferAttachmentParameteriv(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME, &name);
    glBindRenderbuffer(GL_RENDERBUFFER, (GLuint)name);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_STENCIL_SIZE, &bits);
    if (glGetError() != GL_NO_ERROR) {
        return 0;
    }
    return bits;
}

static GLsizei RevenantSKPowerOfTwo(GLsizei value)
{
    GLsizei result = 1;
    while (result < value) {
        result <<= 1;
    }
    return result;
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

static void RevenantSKTileUniforms(RevenantSKRun run, NSUInteger maximumTexture, GLfloat offset[2], GLfloat scale[2])
{
    offset[0] = offset[1] = 0;
    scale[0] = scale[1] = 1;
    CGImageRef image = RevenantSKRunImage(run);
    if (image != NULL) {
        size_t width = CGImageGetWidth(image);
        size_t height = CGImageGetHeight(image);
        RevenantSKTile tile = RevenantSKTileFor(width, height, maximumTexture, run.tile);
        offset[0] = (GLfloat)tile.extentX0 / width;
        offset[1] = (GLfloat)tile.extentY0 / height;
        scale[0] = (GLfloat)width / (tile.extentX1 - tile.extentX0);
        scale[1] = (GLfloat)height / (tile.extentY1 - tile.extentY0);
    }
}

typedef struct {
    GLuint framebuffer[2];
    GLuint texture[2];
    GLsizei width;
    GLsizei height;
    GLsizei textureWidth;
    GLsizei textureHeight;
} RevenantSKPassTargets;

typedef struct {
    BOOL valid;
    GLint framebuffer;
    GLint viewport[4];
    GLfloat origin[2];
    GLfloat size[2];
} RevenantSKPassParent;

@implementation RevenantSKGLRenderer {
    EAGLContext *_context;
    GLuint _program;
    GLint _viewSizeLocation;
    GLint _originLocation;
    GLint _textureLocation;
    GLuint _compositeProgram;
    GLint _compositeTextureLocation;
    GLint _compositeMaskLocation;
    GLint _compositeOriginLocation;
    GLint _compositeViewSizeLocation;
    GLint _compositeTileOffsetLocation;
    GLint _compositeTileScaleLocation;
    GLuint _maskProgram;
    GLint _maskTextureLocation;
    GLint _maskOriginLocation;
    GLint _maskViewSizeLocation;
    GLint _maskTileOffsetLocation;
    GLint _maskTileScaleLocation;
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
    RevenantSKPassTargets _passes[RevenantSKMaximumCropDepth];
    RevenantSKPassParent _parents[RevenantSKMaximumCropDepth];
    GLfloat _origin[2];
    GLfloat _size[2];
    NSInteger _blendMode;
    BOOL _stencil;
    GLint _stencilBox[RevenantSKMaximumCropDepth][4];
    GLuint _depthStencil;
    GLsizei _depthStencilWidth;
    GLsizei _depthStencilHeight;
    BOOL _packedDepthStencil;
    BOOL _discardFramebuffer;
    BOOL _textureNPOT;
    BOOL _copy[RevenantSKMaximumCropDepth];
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
    _program = RevenantSKLinkProgram(RevenantSKFragmentSource);
    _maskProgram = RevenantSKLinkProgram(RevenantSKMaskFragmentSource);
    _compositeProgram = RevenantSKLinkProgram(RevenantSKCompositeFragmentSource);
    BOOL linked = _program != 0 && _maskProgram != 0 && _compositeProgram != 0;
    if (linked) {
        GLint maximum = 0;
        glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maximum);
        _maximumTexture = (NSUInteger)maximum;
        _viewSizeLocation = glGetUniformLocation(_program, "uViewSize");
        _originLocation = glGetUniformLocation(_program, "uOrigin");
        _textureLocation = glGetUniformLocation(_program, "uTexture");
        _compositeTextureLocation = glGetUniformLocation(_compositeProgram, "uTexture");
        _compositeMaskLocation = glGetUniformLocation(_compositeProgram, "uMask");
        _compositeOriginLocation = glGetUniformLocation(_compositeProgram, "uOrigin");
        _compositeViewSizeLocation = glGetUniformLocation(_compositeProgram, "uViewSize");
        _compositeTileOffsetLocation = glGetUniformLocation(_compositeProgram, "uTileOffset");
        _compositeTileScaleLocation = glGetUniformLocation(_compositeProgram, "uTileScale");
        glUseProgram(_program);
        glUniform1i(_textureLocation, 0);
        _tileOffsetLocation = glGetUniformLocation(_program, "uTileOffset");
        _tileScaleLocation = glGetUniformLocation(_program, "uTileScale");
        _maskTextureLocation = glGetUniformLocation(_maskProgram, "uTexture");
        _maskOriginLocation = glGetUniformLocation(_maskProgram, "uOrigin");
        _maskViewSizeLocation = glGetUniformLocation(_maskProgram, "uViewSize");
        _maskTileOffsetLocation = glGetUniformLocation(_maskProgram, "uTileOffset");
        _maskTileScaleLocation = glGetUniformLocation(_maskProgram, "uTileScale");
        const char *extensions = (const char *)glGetString(GL_EXTENSIONS);
        _packedDepthStencil = extensions != NULL && strstr(extensions, "GL_OES_packed_depth_stencil") != NULL;
        _discardFramebuffer = extensions != NULL && strstr(extensions, "GL_EXT_discard_framebuffer") != NULL;
        _textureNPOT = extensions != NULL && (strstr(extensions, "GL_OES_texture_npot") != NULL || strstr(extensions, "GL_IMG_texture_npot") != NULL || strstr(extensions, "GL_APPLE_texture_2D_limited_npot") != NULL);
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

- (void)deletePassTargets
{
    for (NSUInteger level = 0; level < RevenantSKMaximumCropDepth; level++) {
        RevenantSKPassTargets *targets = &_passes[level];
        glDeleteFramebuffers(2, targets->framebuffer);
        glDeleteTextures(2, targets->texture);
        memset(targets, 0, sizeof(*targets));
    }
}

- (void)dealloc
{
    RevenantSKDrawListFree(&_list);
    if (_context == nil) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:_context];
    [self deletePassTargets];
    if (_program != 0) {
        glDeleteProgram(_program);
    }
    if (_maskProgram != 0) {
        glDeleteProgram(_maskProgram);
    }
    if (_compositeProgram != 0) {
        glDeleteProgram(_compositeProgram);
    }
    glDeleteBuffers(1, &_buffer);
    glDeleteTextures(1, &_white);
    glDeleteRenderbuffers(1, &_depthStencil);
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
    GLfloat offset[2];
    GLfloat scale[2];
    RevenantSKTileUniforms(run, _maximumTexture, offset, scale);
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

- (void)setOriginX:(GLfloat)x y:(GLfloat)y width:(GLfloat)width height:(GLfloat)height
{
    if (_origin[0] != x || _origin[1] != y) {
        glUniform2f(_originLocation, x, y);
        _origin[0] = x;
        _origin[1] = y;
    }
    if (_size[0] != width || _size[1] != height) {
        glUniform2f(_viewSizeLocation, width, height);
        _size[0] = width;
        _size[1] = height;
    }
}

- (BOOL)prepareTargets:(RevenantSKPassTargets *)targets width:(GLsizei)width height:(GLsizei)height
{
    if (targets->width == width && targets->height == height && targets->texture[0] != 0) {
        return YES;
    }
    if (targets->texture[0] == 0) {
        glGenFramebuffers(2, targets->framebuffer);
        glGenTextures(2, targets->texture);
    }
    GLsizei textureWidth = _textureNPOT ? width : RevenantSKPowerOfTwo(width);
    GLsizei textureHeight = _textureNPOT ? height : RevenantSKPowerOfTwo(height);
    for (NSUInteger k = 0; k < 2; k++) {
        glBindTexture(GL_TEXTURE_2D, targets->texture[k]);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, textureWidth, textureHeight, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glBindFramebuffer(GL_FRAMEBUFFER, targets->framebuffer[k]);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, targets->texture[k], 0);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
            NSLog(@"SpriteKit: an offscreen pass of %d by %d is incomplete", width, height);
            return NO;
        }
    }
    targets->width = width;
    targets->height = height;
    targets->textureWidth = textureWidth;
    targets->textureHeight = textureHeight;
    _boundTexture = 0;
    return YES;
}

- (void)drawQuadsForRun:(RevenantSKRun)run
{
    if (run.count == 0) {
        return;
    }
    GLuint texture = [self textureForRun:run];
    if (texture == 0) {
        return;
    }
    if (texture != _boundTexture) {
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, texture);
        _boundTexture = texture;
    }
    [self setTileForRun:run];
    if (run.blendMode != _blendMode) {
        RevenantSKSetBlend(run.blendMode);
        _blendMode = run.blendMode;
    }
    glDrawArrays(GL_TRIANGLES, (GLint)run.first, (GLsizei)run.count);
}

- (BOOL)groupNeedsCopyFrom:(NSUInteger)start depth:(NSUInteger)depth
{
    for (NSUInteger i = start + 1; i < _list.runCount; i++) {
        RevenantSKRun run = _list.runs[i];
        if (run.kind == RevenantSKRunCompose && run.depth == depth) {
            return NO;
        }
        if (run.kind == RevenantSKRunDraw && run.blendMode != SKBlendModeAlpha) {
            return YES;
        }
    }
    return NO;
}

- (void)beginPass:(RevenantSKRun)run index:(NSUInteger)index
{
    NSUInteger level = run.depth;
    _copy[level] = [self groupNeedsCopyFrom:index depth:level];
    RevenantSKPassTargets *targets = &_passes[level];
    RevenantSKPassParent *parent = &_parents[level];
    GLsizei width = run.scissor[2], height = run.scissor[3];
    GLint framebuffer = 0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &framebuffer);
    parent->framebuffer = framebuffer;
    glGetIntegerv(GL_VIEWPORT, parent->viewport);
    parent->origin[0] = _origin[0];
    parent->origin[1] = _origin[1];
    parent->size[0] = _size[0];
    parent->size[1] = _size[1];
    parent->valid = NO;
    if (width > (GLsizei)_maximumTexture || height > (GLsizei)_maximumTexture || ![self prepareTargets:targets width:width height:height]) {
        glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
        return;
    }
    parent->valid = YES;
    glBindFramebuffer(GL_FRAMEBUFFER, targets->framebuffer[0]);
    glViewport(0, 0, width, height);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    [self setOriginX:run.scissor[0] y:run.scissor[1] width:width height:height];
    _blendMode = -1;
}

- (void)beginLayerForRun:(RevenantSKRun)run
{
    NSUInteger level = run.depth;
    RevenantSKPassTargets *targets = &_passes[level];
    RevenantSKPassParent *parent = &_parents[level];
    if (!parent->valid) {
        return;
    }
    GLsizei width = run.scissor[2], height = run.scissor[3];
    glBindFramebuffer(GL_FRAMEBUFFER, targets->framebuffer[1]);
    glViewport(0, 0, width, height);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    [self setOriginX:run.scissor[0] y:run.scissor[1] width:width height:height];
    _blendMode = -1;
}

- (void)copyBackgroundForRun:(RevenantSKRun)run
{
    NSUInteger level = run.depth;
    RevenantSKPassTargets *targets = &_passes[level];
    RevenantSKPassParent *parent = &_parents[level];
    if (!parent->valid) {
        return;
    }
    GLsizei width = run.scissor[2], height = run.scissor[3];
    glBindFramebuffer(GL_FRAMEBUFFER, parent->framebuffer);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, targets->texture[1]);
    glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, run.scissor[0] - (GLint)parent->origin[0], run.scissor[1] - (GLint)parent->origin[1], width, height);
    _boundTexture = 0;
    glBindFramebuffer(GL_FRAMEBUFFER, targets->framebuffer[1]);
    glViewport(0, 0, width, height);
    [self setOriginX:run.scissor[0] y:run.scissor[1] width:width height:height];
    _blendMode = -1;
}

- (void)composeRun:(RevenantSKRun)run
{
    NSUInteger level = run.depth;
    RevenantSKPassTargets *targets = &_passes[level];
    RevenantSKPassParent *parent = &_parents[level];
    if (!parent->valid) {
        return;
    }
    glBindFramebuffer(GL_FRAMEBUFFER, parent->framebuffer);
    glViewport(parent->viewport[0], parent->viewport[1], parent->viewport[2], parent->viewport[3]);
    [self setOriginX:parent->origin[0] y:parent->origin[1] width:parent->size[0] height:parent->size[1]];
    glUseProgram(_compositeProgram);
    glUniform1i(_compositeTextureLocation, 0);
    glUniform1i(_compositeMaskLocation, 1);
    glUniform2f(_compositeOriginLocation, parent->origin[0], parent->origin[1]);
    glUniform2f(_compositeViewSizeLocation, parent->size[0], parent->size[1]);
    glUniform2f(_compositeTileOffsetLocation, 0, 0);
    glUniform2f(_compositeTileScaleLocation, (GLfloat)targets->width / targets->textureWidth, (GLfloat)targets->height / targets->textureHeight);
    if (_copy[level]) {
        glDisable(GL_BLEND);
    } else {
        RevenantSKSetBlend(SKBlendModeAlpha);
    }
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, targets->texture[0]);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, targets->texture[1]);
    glDrawArrays(GL_TRIANGLES, (GLint)run.first, (GLsizei)run.count);
    glUseProgram(_program);
    _tileKnown = NO;
    glEnable(GL_BLEND);
    _boundTexture = 0;
    _blendMode = -1;
    parent->valid = NO;
}

- (BOOL)attachDepthStencilWidth:(GLsizei)width height:(GLsizei)height
{
    if (!_packedDepthStencil || width <= 0 || height <= 0) {
        return NO;
    }
    if (_depthStencil == 0) {
        glGenRenderbuffers(1, &_depthStencil);
    }
    if (_depthStencilWidth != width || _depthStencilHeight != height) {
        glBindRenderbuffer(GL_RENDERBUFFER, _depthStencil);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8_OES, width, height);
        _depthStencilWidth = width;
        _depthStencilHeight = height;
    }
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, _depthStencil);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, _depthStencil);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        [self detachDepthStencil];
        return NO;
    }
    return YES;
}

- (void)detachDepthStencil
{
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, 0);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, 0);
}

- (void)beginStencilForRun:(RevenantSKRun)run
{
    NSUInteger level = run.depth;
    GLint bit = (GLint)(1u << level);
    GLint below = bit - 1;
    memcpy(_stencilBox[level], run.scissor, sizeof(_stencilBox[level]));
    glEnable(GL_SCISSOR_TEST);
    glScissor(run.scissor[0], run.scissor[1], run.scissor[2], run.scissor[3]);
    glEnable(GL_STENCIL_TEST);
    glStencilMask(bit);
    glClearStencil(0);
    glClear(GL_STENCIL_BUFFER_BIT);
    glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_FALSE);
    glStencilFunc(GL_EQUAL, below | bit, below);
    glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);
}

- (void)drawMaskForRun:(RevenantSKRun)run
{
    if (run.count == 0) {
        return;
    }
    GLuint texture = [self textureForRun:run];
    if (texture == 0) {
        return;
    }
    GLfloat offset[2];
    GLfloat scale[2];
    RevenantSKTileUniforms(run, _maximumTexture, offset, scale);
    glUseProgram(_maskProgram);
    glUniform1i(_maskTextureLocation, 0);
    glUniform2f(_maskOriginLocation, _origin[0], _origin[1]);
    glUniform2f(_maskViewSizeLocation, _size[0], _size[1]);
    glUniform2f(_maskTileOffsetLocation, offset[0], offset[1]);
    glUniform2f(_maskTileScaleLocation, scale[0], scale[1]);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, texture);
    _boundTexture = texture;
    glDrawArrays(GL_TRIANGLES, (GLint)run.first, (GLsizei)run.count);
    glUseProgram(_program);
}

- (void)beginChildrenStencilForRun:(RevenantSKRun)run
{
    GLint inside = (GLint)((1u << (run.depth + 1)) - 1u);
    glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
    glStencilMask(0);
    glStencilFunc(GL_EQUAL, inside, inside);
    glStencilOp(GL_KEEP, GL_KEEP, GL_KEEP);
}

- (void)endStencilForRun:(RevenantSKRun)run
{
    NSUInteger level = run.depth;
    if (level == 0) {
        glDisable(GL_STENCIL_TEST);
        glDisable(GL_SCISSOR_TEST);
        glStencilMask(0xff);
        return;
    }
    GLint *box = _stencilBox[level - 1];
    glScissor(box[0], box[1], box[2], box[3]);
    GLint inside = (GLint)((1u << level) - 1u);
    glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
    glStencilMask(0);
    glStencilFunc(GL_EQUAL, inside, inside);
    glStencilOp(GL_KEEP, GL_KEEP, GL_KEEP);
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
    GLint renderbuffer = 0;
    BOOL attached = NO;
    _stencil = NO;
    if (_list.groupCount > 0) {
        glGetIntegerv(GL_RENDERBUFFER_BINDING, &renderbuffer);
        _stencil = RevenantSKStencilBits() >= (GLint)RevenantSKMaximumCropDepth;
        if (!_stencil && RevenantSKAttachmentType(GL_DEPTH_ATTACHMENT) == GL_NONE) {
            attached = [self attachDepthStencilWidth:(GLsizei)viewSize.width height:(GLsizei)viewSize.height];
            _stencil = attached;
        }
    }
    if (_list.groupCount > 0) {
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_STENCIL_TEST);
    }
    if (_stencil) {
        glStencilMask(0xff);
        glClearStencil(0);
        glClear(GL_STENCIL_BUFFER_BIT);
    }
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
    _blendMode = -1;
    _origin[0] = _origin[1] = -1e9f;
    _size[0] = _size[1] = -1e9f;
    [self setOriginX:0 y:0 width:viewSize.width height:viewSize.height];
    NSUInteger skipping = NSNotFound;
    for (NSUInteger i = 0; i < _list.runCount; i++) {
        RevenantSKRun run = _list.runs[i];
        if (skipping != NSNotFound) {
            if (run.kind == RevenantSKRunCompose && run.depth == skipping) {
                skipping = NSNotFound;
            }
            continue;
        }
        switch (run.kind) {
            case RevenantSKRunBegin:
                if (_stencil) {
                    [self beginStencilForRun:run];
                    break;
                }
                [self beginPass:run index:i];
                if (!_parents[run.depth].valid) {
                    skipping = run.depth;
                }
                break;
            case RevenantSKRunChildren:
                if (_stencil) {
                    [self beginChildrenStencilForRun:run];
                    break;
                }
                if (_copy[run.depth]) {
                    [self copyBackgroundForRun:run];
                } else {
                    [self beginLayerForRun:run];
                }
                break;
            case RevenantSKRunCompose:
                if (_stencil) {
                    [self endStencilForRun:run];
                    break;
                }
                [self composeRun:run];
                break;
            case RevenantSKRunMask:
                if (_stencil) {
                    [self drawMaskForRun:run];
                    break;
                }
                [self drawQuadsForRun:run];
                break;
            case RevenantSKRunDraw:
                [self drawQuadsForRun:run];
                break;
        }
    }
    if (attached) {
        if (_discardFramebuffer) {
            GLenum attachments[2] = {GL_DEPTH_ATTACHMENT, GL_STENCIL_ATTACHMENT};
            glDiscardFramebufferEXT(GL_FRAMEBUFFER, 2, attachments);
        }
        [self detachDepthStencil];
    }
    if (_list.groupCount > 0) {
        glBindRenderbuffer(GL_RENDERBUFFER, (GLuint)renderbuffer);
    }
    glDisable(GL_BLEND);
    glDisableVertexAttribArray(0);
    glDisableVertexAttribArray(1);
    glDisableVertexAttribArray(2);
    return YES;
}

@end
#endif
