#ifndef REVENANT_EXCHANGE_H
#define REVENANT_EXCHANGE_H

#import <objc/runtime.h>
#include <stdio.h>

static inline BOOL revenant_exchange(Class cls, BOOL classMethod, SEL original, SEL replacement)
{
    Class owner = classMethod ? object_getClass(cls) : cls;
    Method first = owner ? class_getInstanceMethod(owner, original) : NULL;
    Method second = owner ? class_getInstanceMethod(owner, replacement) : NULL;
    if (first && second) {
        method_exchangeImplementations(first, second);
        return YES;
    }
    fprintf(stderr, "revenant: cannot exchange %c[%s %s] with %s: %s\n", classMethod ? '+' : '-', class_getName(cls),
            sel_getName(original), sel_getName(replacement),
            !owner ? "the class is not loaded" : !first ? "the system has no such method" : "the library's method is not attached");
    return NO;
}

#endif
