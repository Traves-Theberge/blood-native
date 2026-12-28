#include <yoga/Yoga.h>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <span>
#include <vector>

extern "C" uint32_t bn_line(float *, size_t, float, float, float, uint32_t, uint32_t, uint32_t);
extern "C" uint32_t bn_wrap(float *, size_t, float, float, float, uint32_t, uint32_t, uint32_t);

extern "C" uint32_t bn_tree(float *, size_t, float *, size_t, float *, size_t, float, float);

struct Fixture {
    const char *name;
    std::vector<float> items;
};

static constexpr YGJustify justify[] = {YGJustifyFlexStart, YGJustifyCenter, YGJustifyFlexEnd,
                                        YGJustifySpaceBetween, YGJustifySpaceAround, YGJustifySpaceEvenly};
static constexpr YGAlign align[] = {YGAlignFlexStart, YGAlignCenter, YGAlignFlexEnd, YGAlignStretch};

static bool check(YGConfigRef config, const Fixture &fixture, YGFlexDirection direction,
                  float gap, uint32_t j, uint32_t a, bool wrap) {
    constexpr float length = 240, cross = 88;
    const bool row = direction == YGFlexDirectionRow || direction == YGFlexDirectionRowReverse;
    const bool reverse = direction == YGFlexDirectionRowReverse || direction == YGFlexDirectionColumnReverse;
    auto root = YGNodeNewWithConfig(config);
    YGNodeStyleSetFlexDirection(root, direction);
    YGNodeStyleSetFlexWrap(root, wrap ? YGWrapWrap : YGWrapNoWrap);
    YGNodeStyleSetAlignContent(root, YGAlignFlexStart);
    YGNodeStyleSetGap(root, YGGutterAll, gap);
    YGNodeStyleSetJustifyContent(root, justify[j]);
    YGNodeStyleSetAlignItems(root, align[a]);
    auto items = fixture.items;
    for (size_t i = 0; i < items.size(); i += 4) {
        auto child = YGNodeNewWithConfig(config);
        (row ? YGNodeStyleSetWidth : YGNodeStyleSetHeight)(child, items[i]);
        if (items[i + 1] >= 0)
            (row ? YGNodeStyleSetHeight : YGNodeStyleSetWidth)(child, items[i + 1]);
        YGNodeStyleSetFlexGrow(child, items[i + 2]);
        YGNodeStyleSetFlexShrink(child, items[i + 3]);
        YGNodeInsertChild(root, child, i / 4);
    }
    YGNodeCalculateLayout(root, row ? length : cross, row ? cross : length, YGDirectionLTR);
    auto layout = wrap ? bn_wrap : bn_line;
    bool ok = layout(items.data(), items.size(), length, cross, gap, j, a, reverse) == 1;
    if (!ok) std::fprintf(stderr, "Blood refused %s\n", fixture.name);
    for (size_t i = 0; ok && i < items.size(); i += 4) {
        auto child = YGNodeGetChild(root, i / 4);
        const float yoga[] = {YGNodeLayoutGetLeft(child), YGNodeLayoutGetTop(child),
                              YGNodeLayoutGetWidth(child), YGNodeLayoutGetHeight(child)};
        for (int k = 0; k < 4; ++k) {
            const float expected = yoga[row ? k : (k ^ 1)];
            const float actual = items[i + k];
            if (!(std::abs(actual - expected) <= 0.001f)) {
                std::fprintf(stderr, "%s %s gap=%g %s %s child=%zu field=%d Blood=%g Yoga=%g\n",
                             fixture.name, YGFlexDirectionToString(direction), gap,
                             YGJustifyToString(justify[j]), YGAlignToString(align[a]), i / 4, k, actual, expected);
                ok = false;
                break;
            }
        }
    }
    YGNodeFreeRecursive(root);
    return ok;
}

static int compare(YGConfigRef config, std::span<const Fixture> fixtures, bool wrap) {
    int total = 0, failures = 0;
    for (const auto &fixture : fixtures)
        for (auto direction : {YGFlexDirectionRow, YGFlexDirectionColumn,
                               YGFlexDirectionRowReverse, YGFlexDirectionColumnReverse})
            for (float gap : {0.f, 6.f, 7.5f})
                for (uint32_t j = 0; j < std::size(justify); ++j)
                    for (uint32_t a = 0; a < std::size(align); ++a) {
                        ++total;
                        if (!check(config, fixture, direction, gap, j, a, wrap)) ++failures;
                    }
    std::printf("Blood vs Yoga on %s lines: %d/%d matched\n", wrap ? "wrapped" : "single", total - failures, total);
    return failures;
}

struct Style {
    int first, count;
    float width, height;
    float grow = 0, shrink = 0, padding = 0, gap = 0;
    int direction = 0, justification = 0, alignment = 0, wrap = 0;
};

static bool checkTree(YGConfigRef config, const char *name, std::span<const Style> styles,
                      float width, float height) {
    constexpr YGFlexDirection axes[] = {YGFlexDirectionColumn, YGFlexDirectionColumnReverse,
                                        YGFlexDirectionRow, YGFlexDirectionRowReverse};
    std::vector<YGNodeRef> nodes(styles.size());
    std::vector<float> input, scratch(styles.size() * 4), output(styles.size() * 4, NAN);
    for (auto &node : nodes) node = YGNodeNewWithConfig(config);
    for (size_t i = 0; i < styles.size(); ++i) {
        const auto &s = styles[i];
        input.insert(input.end(), {float(s.first), float(s.count), s.width, s.height, s.grow, s.shrink,
                                   s.padding, s.gap, float(s.direction), float(s.justification),
                                   float(s.alignment), float(s.wrap)});
        auto node = nodes[i];
        if (i > 0) {
            if (s.width >= 0) YGNodeStyleSetWidth(node, s.width);
            else if (s.width <= -2) YGNodeStyleSetWidthPercent(node, -s.width - 2);
            if (s.height >= 0) YGNodeStyleSetHeight(node, s.height);
            else if (s.height <= -2) YGNodeStyleSetHeightPercent(node, -s.height - 2);
        }
        YGNodeStyleSetFlexGrow(node, s.grow);
        YGNodeStyleSetFlexShrink(node, s.shrink);
        YGNodeStyleSetPadding(node, YGEdgeAll, s.padding);
        YGNodeStyleSetGap(node, YGGutterAll, s.gap);
        YGNodeStyleSetFlexDirection(node, axes[s.direction]);
        YGNodeStyleSetJustifyContent(node, justify[s.justification]);
        YGNodeStyleSetAlignItems(node, align[s.alignment]);
        YGNodeStyleSetFlexWrap(node, s.wrap ? YGWrapWrap : YGWrapNoWrap);
        YGNodeStyleSetAlignContent(node, YGAlignFlexStart);
        for (int k = 0; k < s.count; ++k) YGNodeInsertChild(node, nodes.at(s.first + k), k);
    }
    YGNodeCalculateLayout(nodes[0], width, height, YGDirectionLTR);
    bool ok = bn_tree(input.data(), input.size(), scratch.data(), scratch.size(),
                      output.data(), output.size(), width, height) == 1;
    if (!ok) std::fprintf(stderr, "Blood refused %s at %gx%g\n", name, width, height);
    for (size_t i = 0; ok && i < nodes.size(); ++i) {
        auto node = nodes[i];
        const float expected[] = {YGNodeLayoutGetLeft(node), YGNodeLayoutGetTop(node),
                                  YGNodeLayoutGetWidth(node), YGNodeLayoutGetHeight(node)};
        for (size_t k = 0; k < 4; ++k) {
            float actual = output[i * 4 + k];
            if (!(std::abs(actual - expected[k]) <= 0.001f)) {
                std::fprintf(stderr, "%s %gx%g node=%zu field=%zu Blood=%g Yoga=%g\n",
                             name, width, height, i, k, actual, expected[k]);
                ok = false;
                break;
            }
        }
    }
    YGNodeFreeRecursive(nodes[0]);
    return ok;
}

static int compareTrees(YGConfigRef config) {
    const Style page[] = {
        {1, 3, -1, -1, 0, 0, 12, 8, 0, 0, 3},
        {4, 2, -102, 60, 0, 0, 6, 5, 2, 3, 1},
        {6, 2, -102, 80, 1, 0, 8, 4, 1, 0, 2},
        {0, 0, -1, 32},
        {0, 0, -52, 20}, {0, 0, 24, 24},
        {0, 0, -77, -27}, {0, 0, -52, -52},
    };
    const Style split[] = {
        {1, 2, -1, -1, 0, 0, 10, 6, 3, 0, 1},
        {3, 2, -52, -102, 0, 1, 6, 4, 0, 1, 3},
        {0, 0, -77, -52, 0, 1},
        {5, 2, -102, -52, 0, 0, 5, 2, 2, 0, 3},
        {0, 0, -1, 32},
        {0, 0, -27, -1}, {0, 0, 12, 24, 1},
    };
    const Style tiles[] = {
        {1, 1, -1, -1, 0, 0, 8, 0, 0, 1, 1},
        {2, 4, -102, -77, 0, 0, 12, 8, 2, 4, 1, 1},
        {0, 0, -42, 20}, {0, 0, -42, 42}, {0, 0, -42, 38}, {0, 0, -42, 18},
    };
    int failures = 0, total = 0;
    for (float width : {320.f, 390.f, 428.f})
        for (float height : {480.f, 844.f}) {
            failures += !checkTree(config, "page", page, width, height);
            failures += !checkTree(config, "split", split, width, height);
            failures += !checkTree(config, "tiles", tiles, width, height);
            total += 3;
        }
    std::printf("Blood vs Yoga on nested trees: %d/%d matched\n", total - failures, total);
    return failures;
}

int main() {
    const Fixture fixtures[] = {
        {"single", {43, -1, 0, 0}},
        {"fixed", {18, 25, 0, 0, 54, -1, 0, 0, 27, 9, 0, 0}},
        {"grow", {12, 16, 1, 0, 24, -1, 2, 0, 33, 37, 0, 0}},
        {"partial grow", {10, -1, 0.25f, 0, 40, 16, 0.5f, 0}},
        {"shrink", {132, 10, 0, 1, 100, -1, 0, 2, 48, 24, 0, 0}},
        {"overflow", {140, 104, 0, 0, 124, 39, 0, 0}},
    };
    const Fixture wrapped[] = {
        {"wrap pairs", {114, 15, 0, 0, 100, 23, 0, 0, 82, 18, 0, 0, 90, 12, 0, 0}},
        {"gap breakpoint", {120, 10, 0, 0, 114, 25, 0, 0, 80, 20, 0, 0}},
        {"exact fit", {100, 22, 0, 0, 140, 12, 0, 0, 130, 19, 0, 0}},
        {"wrap grow", {80, 25, 1, 0, 92, -1, 2, 0, 124, 17, 1, 0, 30, 10, 1, 0}},
        {"oversized shrink", {280, 24, 0, 1, 104, 15, 0, 0, 55, -1, 0, 0}},
        {"cross overflow", {160, 44, 0, 0, 136, 31, 0, 0, 155, 46, 0, 0}},
    };
    auto config = YGConfigNew();
    YGConfigSetPointScaleFactor(config, 0);
    int failures = compare(config, fixtures, false);
    failures += compare(config, wrapped, true);
    failures += compareTrees(config);
    YGConfigFree(config);
    return failures != 0;
}
