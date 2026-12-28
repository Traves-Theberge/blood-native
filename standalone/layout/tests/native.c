#include "adapter.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>

static int calls;
static BNSize measure(BNNodeConstRef node, float width, BNMeasureMode wm, float height, BNMeasureMode hm) {
    assert(BNNodeGetContext(node)==&calls && isnan(height) && hm==BNMeasureModeUndefined);
    calls++;
    if (wm==BNMeasureModeUndefined) { assert(isnan(width)); return (BNSize){300,10}; }
    assert(wm==BNMeasureModeAtMost);
    return (BNSize){width,ceilf(300/width)*10};
}

static void constrained(void) {
    BNNodeRef parent=BNNodeNew(), a=BNNodeNew(), b=BNNodeNew();
    BNNodeStyleSetFlexDirection(parent,BNFlexDirectionRow);
    BNNodeStyleSetFlexGrow(a,1);
    BNNodeStyleSetFlexGrow(b,1);
    BNNodeStyleSetMaxWidth(a,30);
    BNNodeInsertChild(parent,a,0);
    BNNodeInsertChild(parent,b,1);
    BNNodeCalculateLayout(parent,200,100,BNDirectionLTR);
    assert(BNNodeLayoutGetWidth(a)==30 && BNNodeLayoutGetWidth(b)==170);
    BNNodeStyleSetPositionType(a,BNPositionTypeAbsolute);
    BNNodeStyleSetPosition(a,BNEdgeRight,10);
    BNNodeStyleSetPosition(a,BNEdgeLeft,165);
    BNNodeStyleSetHeight(a,10);
    BNNodeStyleSetAlignItems(parent,BNAlignCenter);
    BNNodeCalculateLayout(parent,200,100,BNDirectionLTR);
    assert(BNNodeLayoutGetTop(a)==45 && BNNodeLayoutGetLeft(a)==165 && BNNodeLayoutGetWidth(a)==25);
    BNNodeFreeRecursive(parent);
}

static void wrapped(void) {
    BNNodeRef parent=BNNodeNew();
    BNNodeStyleSetFlexDirection(parent,BNFlexDirectionRow);
    BNNodeStyleSetFlexWrap(parent,BNWrapWrapReverse);
    BNNodeStyleSetAlignContent(parent,BNAlignSpaceBetween);
    for (int i=0;i<4;i++) {
        BNNodeRef item=BNNodeNew();
        BNNodeStyleSetWidth(item,60);
        BNNodeStyleSetHeight(item,30);
        BNNodeInsertChild(parent,item,i);
    }
    BNNodeCalculateLayout(parent,140,100,BNDirectionLTR);
    assert(BNNodeLayoutGetTop(BNNodeGetChild(parent,0))==70);
    assert(BNNodeLayoutGetTop(BNNodeGetChild(parent,3))==0);
    BNNodeFreeRecursive(parent);
}

int main(void) {
    constrained();
    wrapped();
    BNNodeRef root=BNNodeNew(), first=BNNodeNew(), second=BNNodeNew(), a=BNNodeNew(), b=BNNodeNew(), c=BNNodeNew();
    BNNodeStyleSetPadding(root,BNEdgeHorizontal,10);
    BNNodeStyleSetPadding(root,BNEdgeLeft,20);
    BNNodeStyleSetPadding(root,BNEdgeStart,15);
    BNNodeStyleSetPadding(root,BNEdgeAll,5);
    BNNodeStyleSetGap(root,BNGutterAll,15);
    BNNodeStyleSetGap(root,BNGutterRow,5);
    BNNodeStyleSetHeight(first,100);
    BNNodeStyleSetFlexDirection(first,BNFlexDirectionRow);
    BNNodeStyleSetWidthPercent(a,50);
    BNNodeStyleSetFlex(b,1);
    BNNodeStyleSetPadding(second,BNEdgeAll,5);
    BNNodeStyleSetMarginPercent(second,BNEdgeLeft,10);
    BNNodeSetContext(c,&calls);
    BNNodeSetMeasureFunc(c,measure);
    BNNodeInsertChild(first,a,0);
    BNNodeInsertChild(first,b,1);
    BNNodeInsertChild(second,c,0);
    BNNodeInsertChild(root,second,0);
    BNNodeInsertChild(root,first,0);
    BNNodeCalculateLayout(root,225,500,BNDirectionLTR);
    assert(BNNodeGetChildCount(root)==2 && BNNodeGetChild(root,1)==second);
    assert(BNNodeLayoutGetLeft(first)==15 && BNNodeLayoutGetTop(first)==5 && BNNodeLayoutGetWidth(first)==200);
    assert(BNNodeLayoutGetWidth(a)==100 && BNNodeLayoutGetLeft(b)==100 && BNNodeLayoutGetWidth(b)==100);
    assert(BNNodeLayoutGetPadding(root,BNEdgeRight)==10);
    assert(BNNodeLayoutGetLeft(second)==35 && BNNodeLayoutGetTop(second)==110 && BNNodeLayoutGetWidth(second)==180);
    assert(BNNodeLayoutGetWidth(c)==170 && BNNodeLayoutGetHeight(c)==20 && BNNodeLayoutGetHeight(second)==30);
    assert(calls==2);
    BNNodeStyleSetDisplay(first,BNDisplayNone);
    BNNodeCalculateLayout(root,125,200,BNDirectionLTR);
    assert(BNNodeLayoutGetWidth(a)==0 && BNNodeLayoutGetTop(second)==5 && BNNodeLayoutGetWidth(c)==80 && BNNodeLayoutGetHeight(c)==40);
    BNNodeStyleSetDisplay(first,BNDisplayFlex);
    BNNodeStyleSetWidth(a,20);
    BNNodeCalculateLayout(root,125,300,BNDirectionLTR);
    assert(BNNodeLayoutGetWidth(a)==20 && BNNodeLayoutGetWidth(b)==80 && BNNodeLayoutGetTop(second)==110);
    BNNodeStyleSetDisplay(root,BNDisplayNone);
    BNNodeCalculateLayout(root,125,300,BNDirectionLTR);
    assert(BNNodeLayoutGetWidth(root)==0 && BNNodeLayoutGetHeight(c)==0);
    BNNodeStyleSetDisplay(root,BNDisplayFlex);
    BNNodeStyleSetMaxWidth(root,125);
    BNNodeCalculateLayout(root,200,300,BNDirectionLTR);
    assert(BNNodeLayoutGetWidth(root)==125 && BNNodeLayoutGetWidth(c)==80);
    BNNodeFreeRecursive(first);
    assert(BNNodeGetChildCount(root)==1 && BNNodeGetChild(root,0)==second);
    BNNodeCalculateLayout(root,125,300,BNDirectionLTR);
    assert(BNNodeLayoutGetTop(second)==5 && BNNodeLayoutGetHeight(c)==40);
    BNNodeFreeRecursive(root);
    puts("Passed BFS, padding precedence, margins, percentages, flex, natural measure, remeasure, hidden descendants and restoration");
}
