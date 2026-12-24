#import "Model3D.h"
#import <Metal/Metal.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <simd/simd.h>
#include <map>
#include <unordered_map>
#include <vector>

#define SEND(ret, ...) ((ret (*)(id, SEL, ##__VA_ARGS__))objc_msgSend)
#define S(x) NSSelectorFromString(@x)
#if __x86_64__
#define SENDM ((simd_float4x4 (*)(id, SEL))objc_msgSend_stret)
#else
#define SENDM ((simd_float4x4 (*)(id, SEL))objc_msgSend)
#endif
typedef simd_float3 V3;
typedef simd_float2 V2;

static void (^say)(NSString *);
static void note(NSString *f, ...) { va_list a; va_start(a, f); NSString *s = [[NSString alloc] initWithFormat:f arguments:a]; va_end(a); if (say) say([@"model: " stringByAppendingString:s]); }

static id get(id o, NSString *key) {
  if (![o respondsToSelector:NSSelectorFromString(key)]) return nil;
  @try { return [o valueForKey:key]; } @catch (NSException *e) { return nil; }
}
static NSInteger num(id o, NSString *key) { return [get(o, key) integerValue]; }
static simd_float4x4 world(id node) { return [node respondsToSelector:S("worldTransform")] ? SENDM(node, S("worldTransform")) : matrix_identity_float4x4; }
static bool matrixIn(id value, simd_float4x4 *m) {
  if (![value isKindOfClass:NSValue.class]) return false;
  NSUInteger size = 0; NSGetSizeAndAlignment([value objCType], &size, NULL);
  if (size == 64) { [value getValue:m size:64]; return true; }
  return false;
}

#pragma mark - Reading

static std::vector<float> floats(id source, int *comps) {
  std::vector<float> out;
  NSData *d = get(source, @"data");
  NSInteger n = num(source, @"vectorCount"), c = num(source, @"componentsPerVector"), b = num(source, @"bytesPerComponent"), stride = num(source, @"dataStride"), at = num(source, @"dataOffset");
  BOOL isFloat = [get(source, @"floatComponents") boolValue], place = [[get(source, @"semantic") description] containsString:@"Position"];
  if (!stride) stride = c * b;
  *comps = (int)c;
  if (!d.length || c < 1 || n < 1 || at + stride * (n - 1) + c * b > (NSInteger)d.length) return out;
  out.resize(n * c);
  const uint8_t *p = (const uint8_t *)d.bytes + at;
  for (NSInteger i = 0; i < n; i++) for (NSInteger k = 0; k < c; k++) {
    const uint8_t *q = p + i * stride + k * b; float v = 0;
    if (b == 4) { memcpy(&v, q, 4); if (!isFloat) { uint32_t u; memcpy(&u, q, 4); v = u; } }
    else if (b == 2) {
      uint16_t u; memcpy(&u, q, 2);
      if (isFloat) { int e = u >> 10 & 31, m = u & 1023; v = e == 0 ? ldexpf(m, -24) : ldexpf(m | 1024, e - 25); if (u >> 15) v = -v; }
      else v = place ? (int16_t)u / 32767.f : u / 65535.f;
    } else if (b == 1) v = *q / 255.f;
    out[i * c + k] = v;
  }
  return out;
}

/// A mesh of many-sided faces. `layers[0]` is the shape, the others are how far each movement pushes every point.
struct Poly {
  std::vector<std::vector<V3>> layers;
  std::vector<V2> uv;
  std::vector<int> count, vi, ti, mat;
};

static id positions(id mesh) { for (id s in get(mesh, @"meshSources")) if ([[get(s, @"semantic") description] containsString:@"Position"]) return s; return nil; }

static bool readShape(id mesh, Poly &p) {
  NSArray *sources = get(mesh, @"meshSources"), *channels = get(mesh, @"meshSourceChannels");
  int pc = 0, tc = 0, posCh = 0, uvCh = -1; std::vector<float> pos, tex;
  for (NSUInteger i = 0; i < sources.count; i++) {
    NSString *what = [get(sources[i], @"semantic") description]; int ch = i < channels.count ? [channels[i] intValue] : (int)i;
    if ([what containsString:@"Position"] && pos.empty()) { pos = floats(sources[i], &pc); posCh = ch; }
    if ([what containsString:@"Texcoord"] && tex.empty()) { tex = floats(sources[i], &tc); uvCh = ch; }
  }
  if (pos.empty() || pc < 3) return false;
  p.layers.assign(1, {});
  for (size_t i = 0; i + 2 < pos.size(); i += pc) p.layers[0].push_back(simd_make_float3(pos[i], pos[i + 1], pos[i + 2]));
  for (size_t i = 0; tc >= 2 && i + 1 < tex.size(); i += tc) p.uv.push_back(simd_make_float2(tex[i], tex[i + 1]));
  if (p.uv.empty()) p.uv.push_back(simd_make_float2(0, 0));
  int part = 0;
  for (id e in get(mesh, @"meshElements")) {
    NSData *d = get(e, @"data"); NSInteger b = num(e, @"bytesPerIndex"), n = num(e, @"primitiveCount"), type = num(e, @"primitiveType"), C = MAX(1, num(e, @"indicesChannelCount"));
    BOOL mixed = [get(e, @"hasInterleavedIndicesChannels") boolValue];
    if (!d.length || !b) { note(@"  part without data"); part++; continue; }
    std::vector<int> ix(d.length / b);
    for (size_t i = 0; i < ix.size(); i++) { uint32_t u = 0; memcpy(&u, (const uint8_t *)d.bytes + i * b, b); ix[i] = u; }
    std::vector<int> sides; size_t from = 0;
    if (type == 4) { if ((size_t)n > ix.size()) return false; sides.assign(ix.begin(), ix.begin() + n); from = n; }
    else if (type == 0) sides.assign(n, 3);
    else { note(@"  part of kind %ld left out", (long)type); part++; continue; }
    size_t corners = 0; for (int s : sides) corners += s;
    if (corners * C + from > ix.size()) { C = MAX(1, (NSInteger)((ix.size() - from) / MAX(corners, 1))); if (corners * C + from > ix.size()) return false; }
    auto at = [&](size_t corner, int ch) { if (ch >= C) ch = (int)C - 1; return ix[from + (mixed || C == 1 ? corner * C + ch : ch * corners + corner)]; };
    size_t c = 0;
    for (int s : sides) {
      bool good = s >= 3;
      for (int k = 0; k < s; k++) if (at(c + k, posCh) >= (int)p.layers[0].size()) good = false;
      if (good) {
        p.count.push_back(s); p.mat.push_back(part);
        for (int k = 0; k < s; k++) { int t = uvCh < 0 ? 0 : at(c + k, uvCh); p.vi.push_back(at(c + k, posCh)); p.ti.push_back(t < (int)p.uv.size() ? t : 0); }
      }
      c += s;
    }
    part++;
  }
  return !p.count.empty();
}

/// Applies the weights in use (the owner's own face shape), and keeps the movements whose names are asked for.
static void readMorphs(id node, Poly &p, NSSet *wanted, NSMutableArray *names) {
  id morpher = get(node, @"morpher"); if (!morpher) return;
  NSArray *targets = get(morpher, @"targets"), *weights = get(morpher, @"weights");
  bool pushes = num(morpher, @"calculationMode") == 1; size_t n = p.layers[0].size(); int used = 0, odd = 0;
  std::vector<V3> plain = p.layers[0];
  for (NSUInteger t = 0; t < targets.count; t++) {
    id mesh = get(targets[t], @"mesh") ?: targets[t]; NSString *name = [get(targets[t], @"name") description] ?: [get(mesh, @"name") description] ?: @"";
    float w = t < weights.count ? [weights[t] floatValue] : 0; bool keep = [wanted containsObject:name];
    if (w == 0 && !keep) continue;
    int c = 0; std::vector<float> v = floats(positions(mesh), &c); if (c < 3) { odd++; continue; }
    std::vector<V3> push(n, simd_make_float3(0, 0, 0)); size_t m = v.size() / c;
    if (m == n) for (size_t i = 0; i < n; i++) push[i] = simd_make_float3(v[i * c], v[i * c + 1], v[i * c + 2]) - (pushes ? simd_make_float3(0, 0, 0) : plain[i]);
    else {                                                        // only the points that move, with their numbers
      id e = [get(mesh, @"meshElements") firstObject]; NSData *d = get(e, @"data"); NSInteger b = num(e, @"bytesPerIndex");
      if (!b || d.length / b < m) { odd++; continue; }
      for (size_t i = 0; i < m; i++) { uint32_t u = 0; memcpy(&u, (const uint8_t *)d.bytes + i * b, b); if (u < n) push[u] = simd_make_float3(v[i * c], v[i * c + 1], v[i * c + 2]) - (pushes ? simd_make_float3(0, 0, 0) : plain[u]); }
    }
    if (w != 0) { used++; for (size_t i = 0; i < n; i++) p.layers[0][i] += push[i] * w; }
    if (keep) { p.layers.push_back(push); [names addObject:name]; }
  }
  note(@"  %lu movements, %d in use, %lu kept, %d not read", (unsigned long)targets.count, used, (unsigned long)names.count, odd);
}

/// Where the points are in the whole Memoji.
static simd_float4x4 place(id node) {
  id skin = get(node, @"skinner"); NSArray *bones = get(skin, @"bones"); simd_float4x4 at = world(node);
  if (bones.count == 1) {
    simd_float4x4 inverse, base = matrix_identity_float4x4;
    bool ok = matrixIn([get(skin, @"boneInverseBindTransforms") firstObject], &inverse);
    for (NSString *k in @[ @"baseMeshBindTransform", @"baseGeometryBindTransform", @"baseModelBindTransform" ]) if ([skin respondsToSelector:NSSelectorFromString(k)]) { base = SENDM(skin, NSSelectorFromString(k)); break; }
    if (ok) { simd_float4x4 m = simd_mul(simd_mul(world(bones[0]), inverse), base); note(@"  bone puts it at %.2f %.2f %.2f, node at %.2f %.2f %.2f", m.columns[3].x, m.columns[3].y, m.columns[3].z, at.columns[3].x, at.columns[3].y, at.columns[3].z); return m; }
  }
  if (bones.count) note(@"  %lu bones, kept in the rest pose", (unsigned long)bones.count);
  return at;
}

#pragma mark - Smoothing

/// One step of Catmull-Clark, the way the engine itself rounds these shapes.
static void smooth(Poly &p) {
  size_t V = p.layers[0].size(), F = p.count.size();
  struct Edge { int a, b, f0 = -1, f1 = -1; bool open = true; };
  std::vector<Edge> edges; std::unordered_map<uint64_t, int> find; std::vector<int> ce(p.vi.size()), start(F);
  size_t c = 0;
  for (size_t f = 0; f < F; f++) {
    start[f] = (int)c; int n = p.count[f];
    for (int k = 0; k < n; k++) {
      int a = p.vi[c + k], b = p.vi[c + (k + 1) % n]; uint64_t key = (uint64_t)MIN(a, b) << 32 | (uint32_t)MAX(a, b);
      auto it = find.find(key); int id;
      if (it == find.end()) { id = (int)edges.size(); find[key] = id; Edge e; e.a = a; e.b = b; e.f0 = (int)f; edges.push_back(e); }
      else { id = it->second; Edge &e = edges[id]; if (e.f1 < 0) { e.f1 = (int)f; e.open = false; } else e.open = true; }
      ce[c + k] = id;
    }
    c += n;
  }
  size_t E = edges.size(); std::vector<int> nf(V, 0), ne(V, 0), rim(V, 0);
  for (int v : p.vi) nf[v]++;
  for (auto &e : edges) { ne[e.a]++; ne[e.b]++; if (e.open) { rim[e.a]++; rim[e.b]++; } }
  for (auto &old : p.layers) {
    std::vector<V3> out(V + E + F, simd_make_float3(0, 0, 0)), sf(V, simd_make_float3(0, 0, 0)), se(V, simd_make_float3(0, 0, 0)), so(V, simd_make_float3(0, 0, 0));
    for (size_t f = 0; f < F; f++) { V3 m = simd_make_float3(0, 0, 0); for (int k = 0; k < p.count[f]; k++) m += old[p.vi[start[f] + k]]; m /= p.count[f]; out[V + E + f] = m; for (int k = 0; k < p.count[f]; k++) sf[p.vi[start[f] + k]] += m; }
    for (size_t i = 0; i < E; i++) {
      Edge &e = edges[i]; V3 mid = (old[e.a] + old[e.b]) * .5f;
      out[V + i] = e.open ? mid : (mid * 2 + out[V + E + e.f0] + out[V + E + e.f1]) * .25f;
      se[e.a] += mid; se[e.b] += mid; if (e.open) { so[e.a] += old[e.b]; so[e.b] += old[e.a]; }
    }
    for (size_t v = 0; v < V; v++) {
      if (!nf[v] || rim[v] == 1 || rim[v] > 2) out[v] = old[v];
      else if (rim[v] == 2) out[v] = old[v] * .75f + so[v] * .125f;
      else { float n = ne[v]; out[v] = (sf[v] / nf[v] + se[v] / n * 2 + old[v] * (n - 3)) / n; }
    }
    old = std::move(out);
  }
  Poly q; std::unordered_map<uint64_t, int> um;
  q.uv = p.uv;
  for (size_t f = 0; f < F; f++) {
    int n = p.count[f], s = start[f]; V2 m = simd_make_float2(0, 0); for (int k = 0; k < n; k++) m += p.uv[p.ti[s + k]];
    int centre = (int)q.uv.size(); q.uv.push_back(m / n); std::vector<int> half(n);
    for (int k = 0; k < n; k++) {
      int a = p.ti[s + k], b = p.ti[s + (k + 1) % n]; uint64_t key = (uint64_t)MIN(a, b) << 32 | (uint32_t)MAX(a, b); auto it = um.find(key);
      if (it == um.end()) { half[k] = (int)q.uv.size(); um[key] = half[k]; q.uv.push_back((p.uv[a] + p.uv[b]) * .5f); } else half[k] = it->second;
    }
    for (int k = 0; k < n; k++) {
      int back = (k + n - 1) % n;
      q.count.push_back(4); q.mat.push_back(p.mat[f]);
      int v[] = {p.vi[s + k], (int)V + ce[s + k], (int)(V + E + f), (int)V + ce[s + back]}, t[] = {p.ti[s + k], half[k], centre, half[back]};
      q.vi.insert(q.vi.end(), v, v + 4); q.ti.insert(q.ti.end(), t, t + 4);
    }
  }
  q.layers = std::move(p.layers); p = std::move(q);
}

#pragma mark - Colours, painted by the engine

@interface Painter : NSObject
@property id<MTLDevice> device;
@property id<MTLCommandQueue> queue;
@property int kinds;
@property NSMutableSet *seen;
@property UIColor *skin;
@end
/// The engine's own stand-in for a picture that is not ready yet: loud pink squares.
static bool standIn(const uint8_t *px, int side) {
  int pink = 0, all = 0; for (int y = side / 16; y < side; y += side / 16) for (int x = side / 16; x < side; x += side / 16) { const uint8_t *p = px + (y * side + x) * 4; all++; pink += p[0] > 190 && p[1] < 90 && p[2] > 170; }
  return pink * 10 > all * 6;
}
@implementation Painter
- (instancetype)init {
  self = [super init]; _device = MTLCreateSystemDefaultDevice(); _queue = [_device newCommandQueue]; _seen = [NSMutableSet set];
  return self;
}
/// The material laid flat: its picture from `lo` to `hi`, without any lamp on it. `mask` paints how solid it is instead.
- (NSData *)paint:(id)material from:(V2)lo to:(V2)hi side:(int)side mask:(BOOL)mask {
  id flat = [material copy];
  NSDictionary *mods = get(material, @"shaderModifiers"); NSMutableDictionary *mine = [NSMutableDictionary dictionary];
  NSString *surface = nil, *fragment = nil, *fragmentKey = @"VFXShaderModifierEntryPointFragment";
  for (NSString *k in mods) {
    if ([k hasSuffix:@"Surface"]) { surface = mods[k]; mine[k] = surface; }
    if ([k hasSuffix:@"Fragment"]) { fragment = mods[k]; fragmentKey = k; }
  }
  NSRange body = [fragment ?: @"" rangeOfString:@"#pragma body"]; NSMutableString *f = [NSMutableString string];
  if (body.location != NSNotFound) [f appendString:[fragment substringToIndex:body.location]];
  [f appendString:@"\n#pragma body\n"];
  if (mask) [f appendString:@"_output.color = float4(_surface.transparent.r, _surface.transparent.a, _surface.diffuse.a, 1.0);\n"];
  else {
    [f appendString:@"float3 flatColour = _surface.diffuse.rgb;\n"];
    if (surface && [surface rangeOfString:@"_surface\\.emission(\\.rgb)?\\s*=" options:NSRegularExpressionSearch].location != NSNotFound) [f appendString:@"flatColour += _surface.emission.rgb;\n"];
    if ([fragment containsString:@"makeup_tex"] && [surface containsString:@"skinlumcurve"])
      [f appendString:@"constexpr sampler flatSampler(coord::normalized, address::repeat, filter::linear);\nfloat4 flatMakeup = makeup_tex.sample(flatSampler, _surface.diffuseTexcoord);\nflatColour = mix(flatColour, flatMakeup.rgb * 1.25 * skinlumcurve, flatMakeup.a);\n"];
    [f appendString:@"_output.color = float4(flatColour, 1.0);\n"];
  }
  mine[fragmentKey] = f;
  SEND(void, id)(flat, S("setShaderModifiers:"), mine);
  if ([flat respondsToSelector:S("setDoubleSided:")]) SEND(void, BOOL)(flat, S("setDoubleSided:"), YES);
  Class Source = NSClassFromString(@"VFXMeshSource"), Element = NSClassFromString(@"VFXMeshElement"), Model = NSClassFromString(@"VFXModel"), Node = NSClassFromString(@"VFXNode");
  V3 v[] = {simd_make_float3(-1, 1, 0), simd_make_float3(1, 1, 0), simd_make_float3(1, -1, 0), simd_make_float3(-1, -1, 0)}, up[] = {simd_make_float3(0, 0, 1), simd_make_float3(0, 0, 1), simd_make_float3(0, 0, 1), simd_make_float3(0, 0, 1)};
  CGPoint t[] = {CGPointMake(lo.x, lo.y), CGPointMake(hi.x, lo.y), CGPointMake(hi.x, hi.y), CGPointMake(lo.x, hi.y)}; uint16_t ix[] = {0, 3, 2, 0, 2, 1};
  id sv = SEND(id, const V3 *, NSInteger)((id)Source, S("meshSourceWithVertices:count:"), v, 4), sn = SEND(id, const V3 *, NSInteger)((id)Source, S("meshSourceWithNormals:count:"), up, 4),
     st = SEND(id, const CGPoint *, NSInteger)((id)Source, S("meshSourceWithTextureCoordinates:count:"), t, 4);
  id el = SEND(id, id, NSInteger, NSInteger, NSInteger)((id)Element, S("meshElementWithData:primitiveType:primitiveCount:bytesPerIndex:"), [NSData dataWithBytes:ix length:sizeof ix], 0, 2, 2);
  id model = SEND(id, id, id)((id)Model, S("modelWithSources:elements:"), @[ sv, sn, st ], @[ el ]);
  SEND(void, id)(model, S("setMaterials:"), @[ flat ]);
  id world = SEND(id)((id)NSClassFromString(@"VFXWorld"), S("world")), root = get(world, @"rootNode"), eye = SEND(id)((id)Node, S("node")), camera = SEND(id)((id)NSClassFromString(@"VFXCamera"), S("camera"));
  SEND(void, BOOL)(camera, S("setUsesOrthographicProjection:"), YES); SEND(void, float)(camera, S("setOrthographicScale:"), 1);
  SEND(void, float)(camera, S("setZNear:"), .1f); SEND(void, float)(camera, S("setZFar:"), 10);
  SEND(void, id)(eye, S("setCamera:"), camera); SEND(void, V3)(eye, S("setPosition:"), simd_make_float3(0, 0, 3));
  SEND(void, id)(root, S("addChildNode:"), eye); SEND(void, id)(root, S("addChildNode:"), SEND(id, id)((id)Node, S("nodeWithModel:"), model));
  id r = SEND(id, id, id)((id)NSClassFromString(@"VFXRenderer"), S("rendererWithCommandQueue:options:"), _queue, nil);
  MTLPixelFormat format = MTLPixelFormatRGBA8Unorm_sRGB;
  if ([r respondsToSelector:S("setPixelFormat:")]) SEND(void, NSUInteger)(r, S("setPixelFormat:"), format);
  if ([r respondsToSelector:S("setBackgroundColor:")]) SEND(void, id)(r, S("setBackgroundColor:"), UIColor.clearColor);
  if ([r respondsToSelector:S("setWorld:")]) SEND(void, id)(r, S("setWorld:"), world); else SEND(void, id)(r, S("setScene:"), world);
  SEND(void, id)(r, S("setPointOfView:"), eye);
  MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:side height:side mipmapped:NO];
  d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead; d.storageMode = MTLStorageModePrivate;
  id<MTLTexture> picture = [_device newTextureWithDescriptor:d]; id<MTLBuffer> back = [_device newBufferWithLength:side * side * 4 options:MTLResourceStorageModeShared];
  NSData *last = nil; bool waiting = false;                       // Apple mixes the skin picture by itself, after the first frames ask for it
  for (int turn = 0; turn < (waiting ? 40 : 12); turn++) {                         // pictures and shaders load by themselves: draw until nothing changes
    @autoreleasepool {
      MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
      pass.colorAttachments[0].texture = picture; pass.colorAttachments[0].loadAction = MTLLoadActionClear; pass.colorAttachments[0].storeAction = MTLStoreActionStore; pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
      id<MTLCommandBuffer> work = [_queue commandBuffer];
      SEND(void, CGRect, id, id)(r, S("renderWithViewport:commandBuffer:passDescriptor:"), CGRectMake(0, 0, side, side), work, pass);
      id<MTLBlitCommandEncoder> copy = [work blitCommandEncoder];
      [copy copyFromTexture:picture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(side, side, 1) toBuffer:back destinationOffset:0 destinationBytesPerRow:side * 4 destinationBytesPerImage:side * side * 4];
      [copy endEncoding]; [work commit]; [work waitUntilCompleted];
    }
    NSData *now = [NSData dataWithBytes:back.contents length:side * side * 4];
    const uint8_t *px = (const uint8_t *)now.bytes; bool drawn = px[(side / 2 * side + side / 2) * 4 + 3] > 0;
    waiting = drawn && standIn(px, side);
    if (turn > 1 && drawn && !waiting && [now isEqual:last]) return now;
    last = now; usleep(turn < 2 ? 60000 : 150000);
  }
  const uint8_t *px = (const uint8_t *)last.bytes; bool drawn = px[(side / 2 * side + side / 2) * 4 + 3] > 0;
  if (waiting) { note(@"  Apple's skin picture never came (%@)", [get(get(material, @"diffuse"), @"contents") class]); return nil; }
  note(@"  picture %@", drawn ? @"kept changing" : @"stayed empty");
  return drawn ? last : nil;
}
@end

#pragma mark - The file

static float linear(float s) { return s <= .04045f ? s / 12.92f : powf((s + .055f) / 1.055f, 2.4f); }

struct Glb {
  NSMutableData *bin = [NSMutableData data];
  NSMutableArray *views = [NSMutableArray array], *accessors = [NSMutableArray array], *images = [NSMutableArray array], *textures = [NSMutableArray array], *materials = [NSMutableArray array], *meshes = [NSMutableArray array], *nodes = [NSMutableArray array];
  int view(const void *p, size_t n, int target) {
    while (bin.length % 4) { uint8_t z = 0; [bin appendBytes:&z length:1]; }
    NSMutableDictionary *v = [@{@"buffer": @0, @"byteOffset": @(bin.length), @"byteLength": @(n)} mutableCopy]; if (target) v[@"target"] = @(target);
    [bin appendBytes:p length:n]; [views addObject:v]; return (int)views.count - 1;
  }
  int accessor(NSDictionary *a) { [accessors addObject:a]; return (int)accessors.count - 1; }
  int vectors(const std::vector<V3> &v, bool range) {
    std::vector<float> f; V3 lo = v[0], hi = v[0]; for (V3 x : v) { f.push_back(x.x); f.push_back(x.y); f.push_back(x.z); lo = simd_min(lo, x); hi = simd_max(hi, x); }
    NSMutableDictionary *a = [@{@"bufferView": @(view(f.data(), f.size() * 4, 34962)), @"componentType": @5126, @"count": @(v.size()), @"type": @"VEC3"} mutableCopy];
    if (range) { a[@"min"] = @[ @(lo.x), @(lo.y), @(lo.z) ]; a[@"max"] = @[ @(hi.x), @(hi.y), @(hi.z) ]; }
    return accessor(a);
  }
  /// Only the points that move are written.
  int pushes(const std::vector<V3> &v, float least) {
    std::vector<uint32_t> ix; std::vector<float> f; V3 lo = simd_make_float3(0, 0, 0), hi = lo;
    for (size_t i = 0; i < v.size(); i++) if (simd_length(v[i]) > least) { ix.push_back((uint32_t)i); f.push_back(v[i].x); f.push_back(v[i].y); f.push_back(v[i].z); lo = simd_min(lo, v[i]); hi = simd_max(hi, v[i]); }
    if (ix.empty()) { ix.push_back(0); f.assign(3, 0); }
    return accessor(@{@"componentType": @5126, @"count": @(v.size()), @"type": @"VEC3", @"min": @[ @(lo.x), @(lo.y), @(lo.z) ], @"max": @[ @(hi.x), @(hi.y), @(hi.z) ],
                      @"sparse": @{@"count": @(ix.size()), @"indices": @{@"bufferView": @(view(ix.data(), ix.size() * 4, 0)), @"componentType": @5125}, @"values": @{@"bufferView": @(view(f.data(), f.size() * 4, 0))}}});
  }
  NSData *file() {
    while (bin.length % 4) { uint8_t z = 0; [bin appendBytes:&z length:1]; }
    NSMutableArray *top = [NSMutableArray array]; for (NSUInteger i = 0; i < nodes.count; i++) [top addObject:@(i)];
    NSMutableArray *all = [nodes mutableCopy]; [all addObject:@{@"name": @"Memoji", @"children": top}];
    NSMutableDictionary *j = [@{@"asset": @{@"version": @"2.0", @"generator": @"Alike"}, @"scene": @0, @"scenes": @[ @{@"nodes": @[ @(nodes.count) ]} ], @"nodes": all, @"meshes": meshes, @"materials": materials, @"accessors": accessors, @"bufferViews": views, @"buffers": @[ @{@"byteLength": @(bin.length)} ]} mutableCopy];
    if (images.count) { j[@"images"] = images; j[@"textures"] = textures; j[@"samplers"] = @[ @{@"magFilter": @9729, @"minFilter": @9987, @"wrapS": @33071, @"wrapT": @33071} ]; }
    NSMutableData *text = [[NSJSONSerialization dataWithJSONObject:j options:0 error:nil] mutableCopy]; while (text.length % 4) [text appendBytes:" " length:1];
    uint32_t head[] = {0x46546C67, 2, (uint32_t)(12 + 8 + text.length + 8 + bin.length)}, h1[] = {(uint32_t)text.length, 0x4E4F534A}, h2[] = {(uint32_t)bin.length, 0x004E4942};
    NSMutableData *out = [NSMutableData dataWithBytes:head length:12]; [out appendBytes:h1 length:8]; [out appendData:text]; [out appendBytes:h2 length:8]; [out appendData:bin];
    return out;
  }
};

static CGImageRef picture(const uint8_t *px, int side, bool solid) CF_RETURNS_RETAINED {
  CGDataProviderRef p = CGDataProviderCreateWithCFData((__bridge CFDataRef)[NSData dataWithBytes:px length:side * side * 4]); CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGImageRef i = CGImageCreate(side, side, 8, 32, side * 4, s, (CGBitmapInfo)(solid ? kCGImageAlphaNoneSkipLast : kCGImageAlphaLast), p, NULL, false, kCGRenderingIntentDefault);
  CGDataProviderRelease(p); CGColorSpaceRelease(s); return i;
}

@implementation Model3D

/// One material of the file, with its picture. Answers its number and the part of the picture it covers.
static int addMaterial(Glb &g, Painter *painter, id material, NSString *name, V2 lo, V2 hi, int side) {
  std::vector<uint8_t> px; bool solid = true;
  NSDictionary *mods = get(material, @"shaderModifiers"); NSMutableString *all = [NSMutableString string]; for (id k in mods) [all appendFormat:@"\n@@@ %@\n%@", k, mods[k]];
#if DEBUG
  if (![painter.seen containsObject:all]) {
    [painter.seen addObject:all]; NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0];
    [[name stringByAppendingString:all] writeToFile:[docs stringByAppendingFormat:@"/shader-%d.txt", painter.kinds] atomically:YES encoding:NSUTF8StringEncoding error:nil]; painter.kinds++;
  }
#endif
  id see = get(get(material, @"transparent"), @"contents"); CGFloat cr = 1, cg = 1, cb = 1, ca = 1; bool plainSee = !see || ([see isKindOfClass:UIColor.class] && [see getRed:&cr green:&cg blue:&cb alpha:&ca] && ca > .99 && cr > .99);
  NSData *colour = painter ? [painter paint:material from:lo to:hi side:side mask:NO] : nil;
  if (colour) {
    px.assign((const uint8_t *)colour.bytes, (const uint8_t *)colour.bytes + colour.length);
    if (!plainSee || [all containsString:@"#pragma transparent"]) {
      NSData *m = [painter paint:material from:lo to:hi side:side mask:YES];
      if (m) {
        const uint8_t *q = (const uint8_t *)m.bytes; int least[3] = {255, 255, 255}, most[3] = {0, 0, 0}; for (int i = 0; i < side * side; i++) for (int k = 0; k < 3; k++) { least[k] = MIN(least[k], q[i * 4 + k]); most[k] = MAX(most[k], q[i * 4 + k]); }
        int use = least[1] < 250 ? 1 : least[2] < 250 ? 2 : least[0] < 250 ? 0 : -1;
        note(@"  see-through: red %d-%d, alpha %d-%d, colour's own %d-%d, using %d", least[0], most[0], least[1], most[1], least[2], most[2], use);
        if (use >= 0) { solid = false; for (int i = 0; i < side * side; i++) px[i * 4 + 3] = (uint8_t)roundf(linear(q[i * 4 + use] / 255.f) * 255); }
      }
    }
  } else {
    UIColor *c = get(get(material, @"diffuse"), @"contents"); CGFloat r = .8, gg = .8, b = .8, a = 1; if ([c isKindOfClass:UIColor.class]) [c getRed:&r green:&gg blue:&b alpha:&a];
    if (![c isKindOfClass:UIColor.class] && painter.skin) [painter.skin getRed:&r green:&gg blue:&b alpha:&a];
    note(@"  no picture for %@, one colour instead: %.2f %.2f %.2f", name, r, gg, b);
    side = 1; px = {(uint8_t)(MIN(1, MAX(0, r)) * 255), (uint8_t)(MIN(1, MAX(0, gg)) * 255), (uint8_t)(MIN(1, MAX(0, b)) * 255), 255};
  }
  bool even = true; for (size_t i = 4; i < px.size() && even; i++) if (abs(px[i] - px[i % 4]) > 1) even = false;
  NSString *low = name.lowercaseString; double rough = [low containsString:@"eye"] && ![low containsString:@"lash"] && ![low containsString:@"brow"] ? .12 : [low containsString:@"glass"] || [low containsString:@"lens"] ? .2 : .6;
  NSMutableDictionary *pbr = [@{@"metallicFactor": @0, @"roughnessFactor": @(rough)} mutableCopy];
  if (even) pbr[@"baseColorFactor"] = @[ @(linear(px[0] / 255.f)), @(linear(px[1] / 255.f)), @(linear(px[2] / 255.f)), @(solid ? 1 : px[3] / 255.f) ];
  else {
    CGImageRef image = picture(px.data(), side, solid); UIImage *ui = [UIImage imageWithCGImage:image]; CGImageRelease(image);
    NSData *raw = solid ? UIImageJPEGRepresentation(ui, .93) : UIImagePNGRepresentation(ui);
    [g.images addObject:@{@"bufferView": @(g.view(raw.bytes, raw.length, 0)), @"mimeType": solid ? @"image/jpeg" : @"image/png", @"name": name}];
    [g.textures addObject:@{@"sampler": @0, @"source": @(g.images.count - 1)}]; pbr[@"baseColorTexture"] = @{@"index": @(g.textures.count - 1)};
  }
  NSMutableDictionary *m = [@{@"name": name, @"doubleSided": @YES, @"pbrMetallicRoughness": pbr} mutableCopy]; if (!solid) m[@"alphaMode"] = @"BLEND";
  [g.materials addObject:m]; return (int)g.materials.count - 1;
}

static void addNode(Glb &g, Painter *painter, id node, NSSet *wanted, float scale, V3 middle) {
  if (num(node, @"hidden") || num(node, @"isHidden") || ([node respondsToSelector:S("opacity")] && [get(node, @"opacity") floatValue] < .01)) return;
  id model = get(node, @"model");
  if (model) @autoreleasepool {
    id mesh = get(model, @"mesh"); NSString *name = [get(node, @"name") description].length ? [get(node, @"name") description] : @"part"; Poly p; NSMutableArray *names = [NSMutableArray array];
    if (readShape(mesh, p)) {
      note(@"%@: %lu points, %lu faces", name, (unsigned long)p.layers[0].size(), (unsigned long)p.count.size());
      readMorphs(node, p, wanted, names);
      NSInteger level = MAX(num(model, @"subdivisionLevel"), num(mesh, @"subdivisionLevel"));
      NSInteger creases = num(get(model, @"edgeCreasesElement"), @"primitiveCount"); if (creases) note(@"  %ld hard edges", (long)creases);
      if (level > 0 && p.count.size() < 20000) smooth(p);
      if (level > 0 && p.count.size() < 9000) smooth(p);
      simd_float4x4 at = place(node); simd_float3x3 turn = simd_matrix(at.columns[0].xyz, at.columns[1].xyz, at.columns[2].xyz);
      for (V3 &v : p.layers[0]) v = (simd_mul(at, simd_make_float4(v, 1)).xyz - middle) * scale;
      for (size_t l = 1; l < p.layers.size(); l++) for (V3 &v : p.layers[l]) v = simd_mul(turn, v) * scale;
      std::vector<V3> normal(p.layers[0].size(), simd_make_float3(0, 0, 0)); size_t c = 0;
      for (int n : p.count) { V3 o = p.layers[0][p.vi[c]], s = simd_make_float3(0, 0, 0); for (int k = 1; k + 1 < n; k++) s += simd_cross(p.layers[0][p.vi[c + k]] - o, p.layers[0][p.vi[c + k + 1]] - o); for (int k = 0; k < n; k++) normal[p.vi[c + k]] += s; c += n; }
      for (V3 &v : normal) { float l = simd_length(v); v = l > 1e-12f ? v / l : simd_make_float3(0, 1, 0); }
      NSArray *materials = get(model, @"materials"); NSMutableArray *parts = [NSMutableArray array]; int last = 0; for (int m : p.mat) last = MAX(last, m);
      for (int part = 0; part <= last; part++) {
        std::unordered_map<uint64_t, uint32_t> find; std::vector<uint32_t> tri; std::vector<int> pv, pt; c = 0;
        for (size_t f = 0; f < p.count.size(); f++) {
          int n = p.count[f];
          if (p.mat[f] == part) {
            std::vector<uint32_t> id(n);
            for (int k = 0; k < n; k++) { uint64_t key = (uint64_t)p.vi[c + k] << 32 | (uint32_t)p.ti[c + k]; auto it = find.find(key); if (it == find.end()) { id[k] = (uint32_t)pv.size(); find[key] = id[k]; pv.push_back(p.vi[c + k]); pt.push_back(p.ti[c + k]); } else id[k] = it->second; }
            for (int k = 1; k + 1 < n; k++) { tri.push_back(id[0]); tri.push_back(id[k]); tri.push_back(id[k + 1]); }
          }
          c += n;
        }
        if (tri.empty()) continue;
        V2 lo = simd_make_float2(1e9, 1e9), hi = -lo; for (int t : pt) { lo = simd_min(lo, p.uv[t]); hi = simd_max(hi, p.uv[t]); }
        if (lo.x >= -.001f && lo.y >= -.001f && hi.x <= 1.001f && hi.y <= 1.001f) { lo = simd_make_float2(0, 0); hi = simd_make_float2(1, 1); }
        V2 span = simd_max(hi - lo, simd_make_float2(1e-5f, 1e-5f)); hi = lo + span;
        id material = materials.count ? materials[part % materials.count] : nil; NSString *title = [NSString stringWithFormat:@"%@ %@", name, [get(material, @"name") description] ?: @""];
        int mat = addMaterial(g, painter, material, title, lo, hi, [name isEqual:@"head"] ? 2048 : 1024);
        std::vector<V3> pos, nor; std::vector<float> uv; for (size_t i = 0; i < pv.size(); i++) { pos.push_back(p.layers[0][pv[i]]); nor.push_back(normal[pv[i]]); V2 u = (p.uv[pt[i]] - lo) / span; uv.push_back(u.x); uv.push_back(u.y); }
        NSMutableDictionary *one = [@{@"mode": @4, @"material": @(mat), @"attributes": @{@"POSITION": @(g.vectors(pos, true)), @"NORMAL": @(g.vectors(nor, false)), @"TEXCOORD_0": @(g.accessor(@{@"bufferView": @(g.view(uv.data(), uv.size() * 4, 34962)), @"componentType": @5126, @"count": @(pos.size()), @"type": @"VEC2"}))},
                                      @"indices": @(g.accessor(@{@"bufferView": @(g.view(tri.data(), tri.size() * 4, 34963)), @"componentType": @5125, @"count": @(tri.size()), @"type": @"SCALAR"}))} mutableCopy];
        if (names.count) { NSMutableArray *moves = [NSMutableArray array]; for (size_t l = 1; l < p.layers.size(); l++) { std::vector<V3> push; for (int v : pv) push.push_back(p.layers[l][v]); [moves addObject:@{@"POSITION": @(g.pushes(push, 1e-6f))}]; } one[@"targets"] = moves; }
        [parts addObject:one];
      }
      if (parts.count) {
        NSMutableDictionary *m = [@{@"name": name, @"primitives": parts} mutableCopy];
        if (names.count) { m[@"extras"] = @{@"targetNames": names}; NSMutableArray *w = [NSMutableArray array]; for (NSUInteger i = 0; i < names.count; i++) [w addObject:@0]; m[@"weights"] = w; }
        [g.meshes addObject:m]; [g.nodes addObject:@{@"name": name, @"mesh": @(g.meshes.count - 1)}];
      }
    } else note(@"%@: shape not read", name);
  }
  for (id child in get(node, @"childNodes")) addNode(g, painter, child, wanted, scale, middle);
}

+ (void)makeFrom:(NSData *)recipe note:(void (^)(NSString *))line done:(void (^)(NSData *))done {
  static dispatch_queue_t one; static dispatch_once_t once; dispatch_once(&once, ^{ one = dispatch_queue_create("model", DISPATCH_QUEUE_SERIAL); });
  dispatch_async(one, ^{
    say = line; NSData *file = nil; NSUserDefaults *kept = NSUserDefaults.standardUserDefaults; double began = CACurrentMediaTime();
    @try {
      __block id avatar = nil;
      dispatch_sync(dispatch_get_main_queue(), ^{                  // the same way and the same thread as the live face
        @try {
          id plain = (id)NSClassFromString(@"AVTMemoji"); NSError *err = nil;
          if (recipe) { avatar = SEND(id, id, NSError **)((id)NSClassFromString(@"AVTAvatar"), S("avatarWithDataRepresentation:error:"), recipe, &err); if (!avatar) note(@"could not open %lu bytes: %@ %ld", (unsigned long)recipe.length, err.domain, (long)err.code); }
#if DEBUG
          if (!avatar) avatar = SEND(id)(plain, S("neutralMemoji"));    // the simulator has nobody's Memoji
#else
          if (!recipe) avatar = SEND(id)(plain, S("neutralMemoji"));
#endif
        } @catch (NSException *e) { note(@"open: %@", e.name); }
      });
#if DEBUG
      if ([NSProcessInfo.processInfo.arguments containsObject:@"-random"]) SEND(void)(avatar, S("randomize"));
#endif
      if ([avatar respondsToSelector:S("update")]) SEND(void)(avatar, S("update"));
      id root = get(avatar, @"avatarNode"); note(@"start %@", avatar ? @"ready" : @"no Memoji");
      NSMutableSet *wanted = [NSMutableSet set]; SEL named = S("blendShapeNameForARKitBlendShapeIndex:");
      if ([avatar respondsToSelector:named]) for (NSUInteger i = 0; i < 51; i++) { NSString *n = SEND(id, NSUInteger)(avatar, named, i); if (n) [wanted addObject:n]; }
      note(@"%lu movements asked for", (unsigned long)wanted.count);
      // if painting ever stops the app, the next try gives the shape with plain colours
      BOOL plain = [kept boolForKey:@"model.busy"]; [kept setBool:!plain forKey:@"model.busy"]; [kept synchronize];
      Painter *painter = plain ? nil : [Painter new]; if (plain) note(@"painting stopped the app last time: plain colours");
      id skin = get(avatar, @"skinColor"); if (skin && ![skin isKindOfClass:UIColor.class] && [skin respondsToSelector:S("CGColor")]) skin = [UIColor colorWithCGColor:SEND(CGColorRef)(skin, S("CGColor"))];
      note(@"skin: %@", skin); if ([skin isKindOfClass:UIColor.class]) painter.skin = skin;
      if (root) { Glb g; addNode(g, painter, root, wanted, .01f, simd_make_float3(0, 0, 0)); if (g.meshes.count) file = g.file(); note(@"%lu parts, %lu pictures, %lu bytes, %.1f s", (unsigned long)g.meshes.count, (unsigned long)g.images.count, (unsigned long)file.length, CACurrentMediaTime() - began); }
    } @catch (NSException *e) { note(@"stopped: %@", e); }
    [kept setBool:NO forKey:@"model.busy"];
    dispatch_async(dispatch_get_main_queue(), ^{ done(file); });
  });
}
@end
