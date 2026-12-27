#include <jni.h>
#include <stdint.h>

#include "blood_app.h"

#define NAME(method) Java_dev_bloodnative_tour_Engine_##method
#define BYTES(buffer) ((uint8_t *)(*env)->GetDirectBufferAddress(env, buffer))
#define SIZE(buffer) ((size_t)(*env)->GetDirectBufferCapacity(env, buffer))


JNIEXPORT jstring JNICALL NAME(trap)(JNIEnv *env, jobject self) {
  const char *text = blood_last_trap_msg();
  return (*env)->NewStringUTF(env, text ? text : "no message");
}

JNIEXPORT jlong JNICALL NAME(open)(JNIEnv *env, jobject self, jobject out) {
  return bn_open(BYTES(out), SIZE(out));
}

JNIEXPORT jlong JNICALL NAME(step)(JNIEnv *env, jobject self, jlong lo, jlong hi, jobject input, jint length, jobject out) {
  return bn_step((uint32_t)lo, (uint32_t)hi, BYTES(input), (size_t)length, BYTES(out), SIZE(out));
}

JNIEXPORT jlong JNICALL NAME(rest)(JNIEnv *env, jobject self, jlong lo, jlong hi, jobject out) {
  return bn_rest((uint32_t)lo, (uint32_t)hi, BYTES(out), SIZE(out));
}



JNIEXPORT jlong JNICALL NAME(close)(JNIEnv *env, jobject self, jlong lo, jlong hi) {
  return bn_close((uint32_t)lo, (uint32_t)hi);
}

#include <yoga/Yoga.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#define Y(name) Java_dev_bloodnative_tour_Yoga_##name
#define NODE(x) ((YGNodeRef)(intptr_t)(x))

JNIEXPORT jlong JNICALL Y(create)(JNIEnv *env, jclass cls) {
    return (jlong)(intptr_t)YGNodeNew();
}

static void release(JNIEnv *env, YGNodeRef node) {
    jobject view = YGNodeGetContext(node);
    if (view) (*env)->DeleteGlobalRef(env, view);
    for (size_t i = 0; i < YGNodeGetChildCount(node); i++)
        release(env, YGNodeGetChild(node, i));
}

JNIEXPORT void JNICALL Y(free)(JNIEnv *env, jclass cls, jlong root) {
    release(env, NODE(root));
    YGNodeFreeRecursive(NODE(root));
}

JNIEXPORT void JNICALL Y(add)(JNIEnv *env, jclass cls, jlong parent, jlong child) {
    YGNodeInsertChild(NODE(parent), NODE(child), YGNodeGetChildCount(NODE(parent)));
}

static _Thread_local JNIEnv *current;
static _Thread_local jclass yoga;

static YGSize sizeView(YGNodeConstRef node, float w, YGMeasureMode wm, float h, YGMeasureMode hm) {
    JNIEnv *env = current;
    YGSize size = {0,0};
    if ((*env)->ExceptionCheck(env)) return size;
    jmethodID method = (*env)->GetStaticMethodID(env, yoga, "size", "(Landroid/view/View;FIFI)[F");
    if (!method) return size;
    jfloatArray a = (*env)->CallStaticObjectMethod(env, yoga, method, YGNodeGetContext(node), w, wm, h, hm);
    if (!a) return size;
    float pair[2];
    (*env)->GetFloatArrayRegion(env, a, 0, 2, pair);
    (*env)->DeleteLocalRef(env,a);
    return (YGSize){pair[0],pair[1]};
}

JNIEXPORT void JNICALL Y(measure)(JNIEnv *env, jclass cls, jlong node, jobject view) {
    YGNodeRef n = NODE(node);
    jobject old = YGNodeGetContext(n);
    if (old) (*env)->DeleteGlobalRef(env,old);
    YGNodeSetContext(n,(*env)->NewGlobalRef(env,view));
    YGNodeSetMeasureFunc(n,sizeView);
}

JNIEXPORT void JNICALL Y(layout)(JNIEnv *env, jclass cls, jlong root, jfloat width, jfloat height) {
    current = env;
    yoga = cls;
    YGNodeCalculateLayout(NODE(root),width,height,YGDirectionLTR);
    current = NULL;
    yoga = NULL;
}

JNIEXPORT jfloatArray JNICALL Y(frame)(JNIEnv *env, jclass cls, jlong node) {
    YGNodeRef n = NODE(node);
    float f[] = {YGNodeLayoutGetLeft(n),YGNodeLayoutGetTop(n),YGNodeLayoutGetWidth(n),YGNodeLayoutGetHeight(n)};
    jfloatArray a = (*env)->NewFloatArray(env,4);
    if (a) (*env)->SetFloatArrayRegion(env,a,0,4,f);
    return a;
}

static int option(const char *v,const char **items) {
    for (int i=0; items[i]; i++) if (!strcmp(items[i],v)) return i;
    return 0;
}

static void apply(YGNodeRef n,const char *key,const char *v) {
    int pct = strchr(v,'%') != NULL;
    float f = strcmp(v,"auto") ? strtof(v,NULL) : NAN;
    const char *align[] = {"auto","flex-start","center","flex-end","stretch","baseline","space-between","space-around","space-evenly",NULL};
    const char *edges[] = {"Left","Top","Right","Bottom","Start","End","Horizontal","Vertical","",NULL};
    const char *positions[] = {"left","top","right","bottom","start","end",NULL};
#define KEY(k) (!strcmp(key,k))
#define DIM(k,p) if (KEY(k)) { (pct ? YGNodeStyleSet##p##Percent : YGNodeStyleSet##p)(n,f); return; }
    DIM("width",Width)
    DIM("height",Height)
    DIM("minWidth",MinWidth)
    DIM("minHeight",MinHeight)
    DIM("maxWidth",MaxWidth)
    DIM("maxHeight",MaxHeight)
    DIM("flexBasis",FlexBasis)
    if (KEY("flex")) YGNodeStyleSetFlex(n,f);
    else if (KEY("flexGrow")) YGNodeStyleSetFlexGrow(n,f);
    else if (KEY("flexShrink")) YGNodeStyleSetFlexShrink(n,f);
    else if (KEY("aspectRatio")) YGNodeStyleSetAspectRatio(n,f);
    else if (KEY("gap") || KEY("rowGap") || KEY("columnGap")) YGNodeStyleSetGap(n,KEY("gap") ? YGGutterAll : KEY("rowGap") ? YGGutterRow : YGGutterColumn,f);
    else if (KEY("flexDirection")) YGNodeStyleSetFlexDirection(n,option(v,(const char*[]){"column","column-reverse","row","row-reverse",NULL}));
    else if (KEY("flexWrap")) YGNodeStyleSetFlexWrap(n,option(v,(const char*[]){"nowrap","wrap","wrap-reverse",NULL}));
    else if (KEY("position")) YGNodeStyleSetPositionType(n,!strcmp(v,"absolute") ? YGPositionTypeAbsolute : YGPositionTypeRelative);
    else if (KEY("justifyContent")) YGNodeStyleSetJustifyContent(n,option(v,(const char*[]){"flex-start","center","flex-end","space-between","space-around","space-evenly",NULL}));
    else if (KEY("alignItems")) YGNodeStyleSetAlignItems(n,option(v,align));
    else if (KEY("alignSelf")) YGNodeStyleSetAlignSelf(n,option(v,align));
    else if (KEY("alignContent")) YGNodeStyleSetAlignContent(n,option(v,align));
    else if (!strncmp(key,"padding",7)) (pct ? YGNodeStyleSetPaddingPercent : YGNodeStyleSetPadding)(n,option(key+7,edges),f);
    else if (!strncmp(key,"margin",6)) {
        int edge = option(key+6,edges);
        if (isnan(f)) YGNodeStyleSetMarginAuto(n,edge);
        else (pct ? YGNodeStyleSetMarginPercent : YGNodeStyleSetMargin)(n,edge,f);
    } else if (KEY("borderWidth")) YGNodeStyleSetBorder(n,YGEdgeAll,f);
    else for (int i = 0; positions[i]; i++) if (KEY(positions[i]))
        (pct ? YGNodeStyleSetPositionPercent : YGNodeStyleSetPosition)(n,i,f);
}

JNIEXPORT void JNICALL Y(style)(JNIEnv *env, jclass cls, jlong node, jstring key, jstring value) {
    const char *k = (*env)->GetStringUTFChars(env,key,NULL);
    const char *v = (*env)->GetStringUTFChars(env,value,NULL);
    apply(NODE(node),k,v);
    (*env)->ReleaseStringUTFChars(env,key,k);
    (*env)->ReleaseStringUTFChars(env,value,v);
}

extern void bn_wave(float *field, size_t count, float x, float pull);
JNIEXPORT void JNICALL Java_dev_bloodnative_tour_LiquidView_wave(JNIEnv *env, jclass cls, jfloatArray a, jfloat x, jfloat pull) {
    float *p = (*env)->GetFloatArrayElements(env,a,NULL);
    if (!p) return;
    bn_wave(p, (*env)->GetArrayLength(env,a), x,pull);
    (*env)->ReleaseFloatArrayElements(env,a,p,0);
}
