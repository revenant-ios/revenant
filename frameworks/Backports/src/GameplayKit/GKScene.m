#import "RevenantGK.h"

@implementation GKScene {
    NSMutableArray<GKEntity *> *_entities;
    NSMutableDictionary<NSString *, GKGraph *> *_graphs;
    id<GKSceneRootNodeType> _rootNode;
}

+ (instancetype)sceneWithFileNamed:(NSString *)filename
{
    return [self sceneWithFileNamed:filename rootNode:nil];
}

+ (instancetype)sceneWithFileNamed:(NSString *)filename rootNode:(id<GKSceneRootNodeType>)rootNode
{
    NSString *path = nil;
    for (NSString *extension in @[@"sks", @"scn"]) {
        path = [[NSBundle mainBundle] pathForResource:filename ofType:extension];
        if (path) {
            break;
        }
    }
    if (!path) {
        return nil;
    }
    [NSException raise:NSInternalInconsistencyException format:@"GKScene cannot read %@: the scene file reader is not built on this backport", path];
    return nil;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _entities = [NSMutableArray array];
        _graphs = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray<GKEntity *> *)entities
{
    return [_entities copy];
}

- (id<GKSceneRootNodeType>)rootNode
{
    return _rootNode;
}

- (void)setRootNode:(id<GKSceneRootNodeType>)rootNode
{
    _rootNode = rootNode;
}

- (NSDictionary<NSString *, GKGraph *> *)graphs
{
    return [_graphs copy];
}

- (void)addEntity:(GKEntity *)entity
{
    if (entity) {
        [_entities addObject:entity];
    }
}

- (void)removeEntity:(GKEntity *)entity
{
    [_entities removeObject:entity];
}

- (void)addGraph:(GKGraph *)graph name:(NSString *)name
{
    if (graph && name) {
        _graphs[name] = graph;
    }
}

- (void)removeGraph:(NSString *)name
{
    [_graphs removeObjectForKey:name];
}

@end
