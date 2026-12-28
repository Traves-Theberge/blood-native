#include <yoga/Yoga.h>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <span>
#include <vector>

#include "../adapter.h"

struct Fixture {
    const char *name;
    std::vector<float> items;
};

static constexpr YGJustify justify[] = {YGJustifyFlexStart, YGJustifyCenter, YGJustifyFlexEnd,
                                        YGJustifySpaceBetween, YGJustifySpaceAround, YGJustifySpaceEvenly};
static constexpr YGAlign align[] = {YGAlignFlexStart, YGAlignCenter, YGAlignFlexEnd, YGAlignStretch};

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
    std::vector<BNNodeRef> actualNodes(styles.size());
    for (auto &node : actualNodes) node = BNNodeNew();
    for (auto &node : nodes) node = YGNodeNewWithConfig(config);
    for (size_t i = 0; i < styles.size(); ++i) {
        const auto &s = styles[i];
        auto native = actualNodes[i];
        if (i > 0) {
            if (s.width >= 0) BNNodeStyleSetWidth(native, s.width);
            else if (s.width <= -2) BNNodeStyleSetWidthPercent(native, -s.width - 2);
            if (s.height >= 0) BNNodeStyleSetHeight(native, s.height);
            else if (s.height <= -2) BNNodeStyleSetHeightPercent(native, -s.height - 2);
        }
        BNNodeStyleSetFlexGrow(native, s.grow);
        BNNodeStyleSetFlexShrink(native, s.shrink);
        BNNodeStyleSetPadding(native, BNEdgeAll, s.padding);
        BNNodeStyleSetGap(native, BNGutterAll, s.gap);
        BNNodeStyleSetFlexDirection(native, BNFlexDirection(axes[s.direction]));
        BNNodeStyleSetJustifyContent(native, BNJustify(justify[s.justification]));
        BNNodeStyleSetAlignItems(native, BNAlign(align[s.alignment]));
        BNNodeStyleSetFlexWrap(native, s.wrap ? BNWrapWrap : BNWrapNoWrap);
        BNNodeStyleSetAlignContent(native, BNAlignFlexStart);
        for (int k = 0; k < s.count; ++k) BNNodeInsertChild(native, actualNodes.at(s.first + k), k);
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
    BNNodeCalculateLayout(actualNodes[0], width, height, BNDirectionLTR);
    bool ok = true;
    for (size_t i = 0; ok && i < nodes.size(); ++i) {
        auto node = nodes[i];
        const float expected[] = {YGNodeLayoutGetLeft(node), YGNodeLayoutGetTop(node),
                                  YGNodeLayoutGetWidth(node), YGNodeLayoutGetHeight(node)};
        auto native = actualNodes[i];
        const float output[] = {BNNodeLayoutGetLeft(native), BNNodeLayoutGetTop(native),
                                BNNodeLayoutGetWidth(native), BNNodeLayoutGetHeight(native)};
        for (size_t k = 0; k < 4; ++k) {
            float actual = output[k];
            if (!(std::abs(actual - expected[k]) <= 0.001f)) {
                std::fprintf(stderr, "%s %gx%g node=%zu field=%zu Blood=%g Yoga=%g\n",
                             name, width, height, i, k, actual, expected[k]);
                ok = false;
                break;
            }
        }
    }
    BNNodeFreeRecursive(actualNodes[0]);
    YGNodeFreeRecursive(nodes[0]);
    return ok;
}

static bool check(YGConfigRef config, const Fixture &fixture, YGFlexDirection direction,
                  float gap, int j, int a, bool wrap) {
    constexpr float length = 240, cross = 88;
    const bool row = direction == YGFlexDirectionRow || direction == YGFlexDirectionRowReverse;
    const auto &items = fixture.items;
    std::vector<Style> styles = {{1, int(items.size() / 4), -1, -1, 0, 0, 0, gap, int(direction), j, a, int(wrap)}};
    for (size_t i = 0; i < items.size(); i += 4) {
        styles.push_back({0, 0, row ? items[i] : items[i + 1], row ? items[i + 1] : items[i], items[i + 2], items[i + 3]});
    }
    char name[160];
    std::snprintf(name, sizeof(name), "%s %s gap=%g %s %s", fixture.name, YGFlexDirectionToString(direction),
                  gap, YGJustifyToString(justify[j]), YGAlignToString(align[a]));
    return checkTree(config, name, styles, row ? length : cross, row ? cross : length);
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
