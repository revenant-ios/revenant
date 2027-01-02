# SceneKit physics on iOS 6: the ray, contact and sweep tests, and the hit result's bone

Missing: physics bodies and shapes, a collision detector between shapes, and the link from a scene's nodes to their bodies.

## What exists

`SCNPhysicsWorld` (`frameworks/Backports/src/SceneKit/SCNPhysicsWorld.m`) keeps gravity, speed, the time step, behaviours and
the contact delegate, and simulates nothing. The backport has no `SCNPhysicsBody` and no `SCNPhysicsShape`: the classes are
proxies with no members, and `SCNNode` has no `physicsBody` property. So no node can carry a body, and the three queries
(`rayTestWithSegmentFromPoint:toPoint:options:`, `contactTestBetweenBody:andBody:options:`, `contactTestWithBody:options:`) and
`convexSweepTestWithShape:fromTransform:toTransform:options:` can only answer for a world with no bodies. They answer `@[]`.

## What the answer should be

On Apple, the ray test returns the hits of the bodies the segment crosses, filtered by the options' collision masks, and the
contact and sweep tests return contacts between bodies. Each needs the body and its shape, and the contact and sweep tests need
a collision detector between shapes. None of that exists here. The picking code in `RevenantSCNPicking.m` hits geometry, not
physics shapes, so it does not answer a physics query.

This is a missing subsystem (bodies, shapes, a detector), not one wrong answer. It is left as it is: an empty list is the
answer for a world with no bodies, and no body can be made to test against.

## SCNHitTestResult.boneNode

`-[SCNHitTestResult boneNode]` answers nil (`SCNHitTestResult.m`). Apple answers the bone node of a skinned hit, and nil for
geometry that is not skinned. The port has no skinning, so nil is the answer for every hit it produces.
