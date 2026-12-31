typedef struct {
    const char *car;
    const char *name;
    unsigned scale;
    const char *encoding;
} RevenantProbeImage;

typedef struct {
    const char *car;
    const char *name;
    unsigned idiom;
} RevenantProbeColour;

static const RevenantProbeImage RevenantProbeImages[] = {
    {"Assets.car", "Pattern", 1, "uncompressed"},
    {"Assets.car", "Pattern", 2, "palette"},
    {"Assets.car", "Template", 1, "palette"},
    {"Assets.car", "Gray", 1, "legacy deepmap"},
    {"Assets.car", "Vector", 1, "rle"},
    {"Assets.car", "Vector", 3, "zip"},
    {"Assets9.car", "Pattern", 2, "lzfse"},
    {"Assets9.car", "Gray", 1, "rle gray"},
    {"Assets9.car", "Vector", 3, "lzfse"},
};

static const RevenantProbeColour RevenantProbeColours[] = {
    {"Assets.car", "Brand", 0},
    {"Assets.car", "Wide", 0},
    {"Assets.car", "Grey", 0},
    {"Assets.car", "Extended", 0},
    {"Assets.car", "Idiomatic", 1},
};
