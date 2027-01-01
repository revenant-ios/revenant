local layout = import("revenant.apple.device_layout", {anonymous = true})
function stub()
    return {
        {
            library = "SceneKitBackports",
            installName = layout.lib("org.revenant.backports") .. "/libSceneKitBackports.dylib",
            targets = {"armv7-ios", "arm64-ios", "arm64e-ios"},
            objcClasses = {
                "SCNGeometry",
                "SCNGeometryElement",
                "SCNGeometrySource",
                "SCNHitTestResult",
                "SCNMaterial",
                "SCNNode",
                "SCNScene",
                "SCNView",
            },
            symbols = {
                "_SCNGeometrySourceSemanticNormal",
                "_SCNGeometrySourceSemanticTexcoord",
                "_SCNGeometrySourceSemanticVertex",
                "_SCNLightingModelConstant",
                "_SCNLightingModelPhysicallyBased",
                "_SCNLightingModelShadowOnly",
                "_SCNMatrix4Identity",
            },
        },
    }
end
