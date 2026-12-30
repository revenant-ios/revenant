# The type an image was decoded from

`CGImageGetUTType` (iOS 9) answers with the uniform type of the file an image was decoded from. iOS 6 keeps that type
nowhere a program can ask for it, so the Backports attach it to the image when it is made, as an associated object. The
type goes with the image: on iOS 6.1.3 an object attached to a `CGImage` is released when the image is.

| Image | Type |
| --- | --- |
| `CGImageSourceCreateImageAtIndex` | the type of the source |
| `CGImageCreateWithPNGDataProvider`, `CGImageCreateWithJPEGDataProvider` | `public.png`, `public.jpeg` |
| `CGImageCreateCopy`, `CGImageCreateCopyWithColorSpace` | the type of the image copied |
| a thumbnail of an image source, a part of an image, a drawn image | `NULL` |

These are the answers macOS gives.

## What is not covered

- An image that UIKit decodes itself, such as `+[UIImage imageWithData:]`: UIKit calls the system's functions, not the
  Backports', so the answer is `NULL`.
- A program that gets the Backports from the gateway: it binds the four functions above to the system, which has them, so
  the answer is `NULL` too.

## Check

The runtime case `coregraphics_image_type` (`frameworks/Backports/tests/runtime/cases/`).
