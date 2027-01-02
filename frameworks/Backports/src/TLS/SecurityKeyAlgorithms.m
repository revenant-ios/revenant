#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <Security/Security.h>

const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA1) = CFSTR("algid:sign:RSA:message-PKCS1v15:SHA1");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256) = CFSTR("algid:sign:RSA:message-PKCS1v15:SHA256");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA384) = CFSTR("algid:sign:RSA:message-PKCS1v15:SHA384");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA512) = CFSTR("algid:sign:RSA:message-PKCS1v15:SHA512");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePSSSHA256) = CFSTR("algid:sign:RSA:message-PSS:SHA256:SHA256:32");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePSSSHA384) = CFSTR("algid:sign:RSA:message-PSS:SHA384:SHA384:48");
const CFStringRef BACKPORT_IMPL(kSecKeyAlgorithmRSASignatureMessagePSSSHA512) = CFSTR("algid:sign:RSA:message-PSS:SHA512:SHA512:64");
