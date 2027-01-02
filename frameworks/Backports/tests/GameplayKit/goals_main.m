#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>

static GKAgent2D *make_agent(vector_float2 position, vector_float2 velocity, float maxSpeed)
{
    GKAgent2D *agent = [[GKAgent2D alloc] init];
    agent.position = position;
    agent.maxSpeed = maxSpeed;
    agent.maxAcceleration = 2.0f;
    float speed = sqrtf(velocity.x * velocity.x + velocity.y * velocity.y);
    agent.rotation = speed > 0.0f ? atan2f(velocity.y, velocity.x) : 0.0f;
    agent.speed = speed;
    return agent;
}

static GKAgent2D *make_point(vector_float2 position, vector_float2 velocity)
{
    return make_agent(position, velocity, 1.0f);
}

static void step(GKAgent2D *agent, GKGoal *goal)
{
    agent.behavior = [GKBehavior behaviorWithGoal:goal weight:1.0f];
    [agent updateWithDeltaTime:1.0];
}

int main(void)
{
    @autoreleasepool {
        GKAgent2D *away = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        GKAgent2D *threat = make_point((vector_float2){1, 0}, (vector_float2){0, 0});
        step(away, [GKGoal goalToFleeAgent:threat]);
        printf("flee moves away from the target %d\n", away.position.x < 0.0f);

        GKAgent2D *runner = make_agent((vector_float2){0, 0}, (vector_float2){1, 0}, 2.0f);
        step(runner, [GKGoal goalToReachTargetSpeed:1.5f]);
        printf("reach target speed speeds up toward the value %d\n", runner.speed > 1.0f && fabsf(runner.speed - 1.5f) < fabsf(1.0f - 1.5f));
        printf("reach target speed stays at most maxSpeed %d\n", runner.speed <= runner.maxSpeed + 1e-4f);

        GKAgent2D *still = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        step(still, [GKGoal goalToReachTargetSpeed:1.5f]);
        printf("reach target speed from rest keeps still %d\n", still.speed == 0.0f);

        GKAgent2D *pusher = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        GKAgent2D *neighbour = make_point((vector_float2){1, 0}, (vector_float2){0, 0});
        step(pusher, [GKGoal goalToSeparateFromAgents:@[neighbour] maxDistance:3.0f maxAngle:(float)M_PI]);
        printf("separate moves away from the neighbour %d\n", pusher.position.x < 0.0f);

        GKAgent2D *aligner = make_agent((vector_float2){0, 0}, (vector_float2){1, 0}, 2.0f);
        GKAgent2D *mover = make_agent((vector_float2){1, 0}, (vector_float2){0, 1}, 2.0f);
        step(aligner, [GKGoal goalToAlignWithAgents:@[mover] maxDistance:3.0f maxAngle:(float)M_PI]);
        printf("align turns toward the neighbour velocity %d\n", aligner.velocity.y > 0.0f);

        GKAgent2D *gatherer = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        GKAgent2D *far = make_point((vector_float2){5, 0}, (vector_float2){0, 0});
        step(gatherer, [GKGoal goalToCohereWithAgents:@[far] maxDistance:10.0f maxAngle:(float)M_PI]);
        printf("cohere moves toward the group %d\n", gatherer.position.x > 0.0f);

        GKAgent2D *seeker = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        GKAgent2D *goal = make_point((vector_float2){0, 10}, (vector_float2){0, 0});
        step(seeker, [GKGoal goalToSeekAgent:goal]);
        printf("seek moves toward the target %d\n", seeker.position.y > 0.0f && fabsf(seeker.position.x) < 1e-4f);

        GKAgent2D *interceptor = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        GKAgent2D *moving = make_point((vector_float2){0, 10}, (vector_float2){1, 0});
        step(interceptor, [GKGoal goalToInterceptAgent:moving maxPredictionTime:5.0]);
        printf("intercept moves toward the predicted target %d\n", interceptor.position.y > 0.0f && interceptor.position.x > 0.0f);

        GKAgent2D *bypass = make_agent((vector_float2){0, 0}, (vector_float2){1, 0}, 2.0f);
        GKAgent2D *crossing = make_point((vector_float2){2, 0}, (vector_float2){-1, 0});
        GKBehavior *none = [GKBehavior behaviorWithGoal:[GKGoal goalToWander:0.0f] weight:0.0f];
        bypass.behavior = none;
        [bypass updateWithDeltaTime:1.0];
        GKAgent2D *avoider = make_agent((vector_float2){0, 0}, (vector_float2){1, 0}, 2.0f);
        step(avoider, [GKGoal goalToAvoidAgents:@[crossing] maxPredictionTime:3.0]);
        printf("avoid agents deflects from a collision course %d\n", fabsf(avoider.position.y) > 0.0f);

        GKAgent2D *obstacleAvoider = make_agent((vector_float2){0, 0}, (vector_float2){1, 0}, 2.0f);
        GKCircleObstacle *obstacle = [GKCircleObstacle obstacleWithRadius:1.0f];
        obstacle.position = (vector_float2){3, 0};
        step(obstacleAvoider, [GKGoal goalToAvoidObstacles:@[obstacle] maxPredictionTime:3.0]);
        printf("avoid obstacles deflects around a circle %d\n", fabsf(obstacleAvoider.position.y) > 0.0f);

        vector_float2 points[] = {{0, 0}, {10, 0}, {10, 10}};
        GKPath *path = [GKPath pathWithPoints:points count:3 radius:1.0f cyclical:NO];
        GKAgent2D *follower = make_agent((vector_float2){0, 0}, (vector_float2){0, 0}, 2.0f);
        step(follower, [GKGoal goalToFollowPath:path maxPredictionTime:1.0 forward:YES]);
        printf("follow path moves along the path %d\n", follower.position.x > 0.0f);

        GKAgent2D *stayer = make_agent((vector_float2){0, 5}, (vector_float2){0, 0}, 2.0f);
        step(stayer, [GKGoal goalToStayOnPath:path maxPredictionTime:0.0]);
        printf("stay on path moves back toward the path %d\n", stayer.position.y < 5.0f);
        GKAgent2D *inside = make_agent((vector_float2){4, 0.5f}, (vector_float2){0, 0}, 2.0f);
        step(inside, [GKGoal goalToStayOnPath:path maxPredictionTime:0.0]);
        printf("stay on path inside the radius keeps still %d\n", inside.speed == 0.0f);

        GKAgent3D *flyer = [[GKAgent3D alloc] init];
        flyer.maxSpeed = 2.0f;
        flyer.maxAcceleration = 2.0f;
        GKAgent3D *beacon = [[GKAgent3D alloc] init];
        beacon.position = (vector_float3){0, 0, 10};
        flyer.behavior = [GKBehavior behaviorWithGoal:[GKGoal goalToSeekAgent:beacon] weight:1.0f];
        [flyer updateWithDeltaTime:1.0];
        printf("3d seek moves toward the target %d\n", flyer.position.z > 0.0f && fabsf(flyer.position.x) < 1e-4f);
    }
    return 0;
}
