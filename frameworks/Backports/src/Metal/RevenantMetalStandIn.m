#import <Foundation/Foundation.h>
#import <OpenGLES/EAGL.h>
#import "RevenantMetalStandIn.h"
#import "RevenantMetal.h"

static EAGLContext *RevenantMetalStandInContext;
static GLuint RevenantMetalStandInFramebuffer;

BOOL RevenantMetalStandInStorage(NSUInteger channels, NSUInteger channelBytes, NSUInteger width, NSUInteger height)
{
    static const GLenum bytes[5] = {0, GL_R8_EXT, GL_RG8_EXT, 0, GL_RGBA8_OES};
    static const GLenum halves[5] = {0, GL_R16F_EXT, GL_RG16F_EXT, 0, GL_RGBA16F_EXT};
    GLenum storage = channels > 4 ? 0 : channelBytes == 1 ? bytes[channels] : channelBytes == 2 ? halves[channels] : 0;
    if (!storage)
        return NO;
    glRenderbufferStorage(GL_RENDERBUFFER, storage, (GLsizei)width, (GLsizei)height);
    return YES;
}

static GLuint compiled(GLenum kind, const char *source)
{
    GLuint shader = glCreateShader(kind);
    glShaderSource(shader, 1, &source, NULL);
    glCompileShader(shader);
    return shader;
}

static BOOL prepare(EAGLContext *context)
{
    if (RevenantMetalStandInContext)
        return [EAGLContext setCurrentContext:RevenantMetalStandInContext];
    EAGLContext *created = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2 sharegroup:context.sharegroup];
    if (!created || ![EAGLContext setCurrentContext:created])
        return NO;
    GLuint vertex = compiled(GL_VERTEX_SHADER, "attribute vec2 a_position; varying highp vec2 v_at; void main() { v_at = a_position * 0.5 + 0.5; gl_Position = vec4(a_position, 0.0, 1.0); }");
    GLuint fragment = compiled(GL_FRAGMENT_SHADER, "varying highp vec2 v_at; uniform highp sampler2D u_texture; void main() { gl_FragColor = texture2D(u_texture, v_at); }");
    GLuint program = glCreateProgram();
    glAttachShader(program, vertex);
    glAttachShader(program, fragment);
    glBindAttribLocation(program, 0, "a_position");
    glLinkProgram(program);
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    GLint linked = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (!linked) {
        glDeleteProgram(program);
        return NO;
    }
    static const GLfloat corners[] = {-1, -1, 1, -1, -1, 1, 1, 1};
    glUseProgram(program);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, corners);
    glDisable(GL_DITHER);
    glGenFramebuffers(1, &RevenantMetalStandInFramebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, RevenantMetalStandInFramebuffer);
    RevenantMetalStandInContext = created;
    return YES;
}

BOOL RevenantMetalStandInLoad(EAGLContext *context, GLuint renderbuffer, GLuint texture, NSUInteger level, NSUInteger levels, NSUInteger width, NSUInteger height)
{
    if (!context)
        return NO;
    glFlush();
    BOOL drawn = NO;
    if (prepare(context)) {
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
        glBindTexture(GL_TEXTURE_2D, texture);
        GLint least = GL_LINEAR, most = GL_LINEAR, last = 0;
        BOOL bounded = levels > 1 && RevenantMetalDeviceHasExtension("GL_APPLE_texture_max_level");
        glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, &least);
        glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, &most);
        if (bounded) {
            glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL_APPLE, &last);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL_APPLE, (GLint)levels - 1);
        }
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, level ? GL_NEAREST_MIPMAP_NEAREST : GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glViewport(0, 0, (GLsizei)width, (GLsizei)height);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE) {
            glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
            drawn = glGetError() == GL_NO_ERROR;
        }
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, least);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, most);
        if (bounded)
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL_APPLE, last);
        glBindTexture(GL_TEXTURE_2D, 0);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, 0);
        glFlush();
    }
    [EAGLContext setCurrentContext:context];
    return drawn;
}

void RevenantMetalStandInDrop(void)
{
    RevenantMetalStandInContext = nil;
    RevenantMetalStandInFramebuffer = 0;
}
