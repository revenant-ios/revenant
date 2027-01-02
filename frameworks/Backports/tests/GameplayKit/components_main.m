#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>
#import <SpriteKit/SpriteKit.h>
#import <SceneKit/SceneKit.h>

static NSString *class_name(id object)
{
    NSString *name = NSStringFromClass([object class]);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

int main(void)
{
    @autoreleasepool {
        SKNode *spriteNode = [SKNode node];
        GKSKNodeComponent *spriteComponent = [GKSKNodeComponent componentWithNode:spriteNode];
        printf("sk component class %s\n", class_name(spriteComponent).UTF8String);
        printf("sk component keeps node %d\n", spriteComponent.node == spriteNode);
        printf("sk component is component %d\n", [spriteComponent isKindOfClass:[GKComponent class]]);
        GKSKNodeComponent *spriteCopy = [spriteComponent copy];
        printf("sk copy class %s keeps node %d\n", class_name(spriteCopy).UTF8String, spriteCopy.node == spriteNode);
        GKSKNodeComponent *empty = [[GKSKNodeComponent alloc] initWithNode:nil];
        printf("sk empty node %s\n", empty.node ? "set" : "nil");
        empty.node = spriteNode;
        printf("sk set node keeps %d\n", empty.node == spriteNode);
        printf("sk supportsSecureCoding %d\n", [GKSKNodeComponent supportsSecureCoding]);
        NSData *spriteArchive = [NSKeyedArchiver archivedDataWithRootObject:spriteComponent];
        GKSKNodeComponent *spriteRestored = [NSKeyedUnarchiver unarchiveObjectWithData:spriteArchive];
        printf("sk restored class %s node class %s\n", class_name(spriteRestored).UTF8String, class_name(spriteRestored.node).UTF8String);

        SCNNode *sceneNode = [SCNNode node];
        GKSCNNodeComponent *sceneComponent = [GKSCNNodeComponent componentWithNode:sceneNode];
        printf("scn component class %s\n", class_name(sceneComponent).UTF8String);
        printf("scn component keeps node %d\n", sceneComponent.node == sceneNode);
        GKSCNNodeComponent *sceneCopy = [sceneComponent copy];
        printf("scn copy keeps node %d\n", sceneCopy.node == sceneNode);
        printf("scn supportsSecureCoding %d\n", [GKSCNNodeComponent supportsSecureCoding]);

        GKEntity *entity = [GKEntity entity];
        [entity addComponent:spriteComponent];
        printf("entity components %lu\n", (unsigned long)entity.components.count);
        GKComponent *found = [entity componentForClass:[GKSKNodeComponent class]];
        printf("entity finds sk component %d\n", found == spriteComponent);
        printf("entity missing scn component %s\n", [entity componentForClass:[GKSCNNodeComponent class]] ? "found" : "nil");
        [entity removeComponentForClass:[GKSKNodeComponent class]];
        printf("entity after remove %lu\n", (unsigned long)entity.components.count);

        GKScene *scene = [[GKScene alloc] init];
        printf("scene class %s\n", class_name(scene).UTF8String);
        printf("scene starts empty %lu graphs %lu root %s\n", (unsigned long)scene.entities.count, (unsigned long)scene.graphs.count, scene.rootNode ? "set" : "nil");
        GKEntity *first = [GKEntity entity];
        GKEntity *second = [GKEntity entity];
        [scene addEntity:first];
        [scene addEntity:second];
        [scene addEntity:first];
        printf("scene entities after adds %lu\n", (unsigned long)scene.entities.count);
        printf("scene keeps order %d\n", scene.entities[0] == first && scene.entities[1] == second);
        [scene removeEntity:first];
        printf("scene entities after remove %lu\n", (unsigned long)scene.entities.count);
        [scene removeEntity:first];
        printf("scene remove missing keeps %lu\n", (unsigned long)scene.entities.count);
        GKGraph *graph = [GKGraph graphWithNodes:@[]];
        [scene addGraph:graph name:@"navigation"];
        printf("scene graph named %d\n", scene.graphs[@"navigation"] == graph);
        [scene removeGraph:@"navigation"];
        printf("scene graphs after remove %lu\n", (unsigned long)scene.graphs.count);
        printf("scene missing file -> %s\n", [GKScene sceneWithFileNamed:@"revenant-no-such-scene"] ? "scene" : "nil");
    }
    return 0;
}
