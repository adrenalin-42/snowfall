cbuffer Uniforms : register(b0) {
    float2 viewSize;
    float scale;
    float time;
    float columnWidth;
    int columnCount;
    float pileTop;
    int occluderCount;
    float2 origin;
    float pileBottom;
    int heightOffset;
    float4 light;
    float4 shadowTint;
    float4 festive; // Santa hats on, how much the lights twinkle, opacity of the decorations
    float4 occluders[16]; // MAX_OCCLUDERS in render.rs
};

Buffer<float> heights : register(t0);

float hash(float2 p) {
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

// A Santa hat on a head of radius 1 around the origin, facing right: distances to its white trim (x) and red cloth (y).
float2 santaHat(float2 p) {
    float2 trim = abs(p - float2(0.02, 0.66 + p.x * 0.05)) - float2(0.68, 0.02);
    float white = length(max(trim, 0.0)) + min(max(trim.x, trim.y), 0.0) - 0.15;
    // The cone leans back, then its tip folds over and hangs behind the head.
    float2 q = p - float2(0.0, 0.70);
    float up = saturate(q.y / 0.86);
    float middle = -0.34 * up * up;
    float red = max(abs(q.x - middle) - lerp(0.70, 0.17, pow(up, 0.85)), max(-q.y, q.y - 0.86)) * 0.8;
    float2 a = float2(-0.32, 0.76), b = float2(-1.02, 0.36);
    float along = saturate(dot(q - a, b - a) / dot(b - a, b - a));
    red = min(red, length(q - lerp(a, b, along)) - lerp(0.20, 0.09, along));
    white = min(white, length(q - float2(-1.08, 0.27)) - 0.19);
    return float2(white, red);
}

struct SpriteIn {
    float2 position : POSITION;
    float2 velocity : VELOCITY;
    float size : SIZE;
    float alpha : ALPHA;
    float soft : SOFT;
    float tintAmount : TINTAMOUNT;
    float3 tintColor : TINTCOLOR;
    float lump : LUMP;
    float ball : BALL;
    float angle : ANGLE;
    uint vid : SV_VertexID;
};

struct SpriteOut {
    float4 position : SV_Position;
    float2 coord : TEXCOORD0;
    float alpha : ALPHA;
    float soft : SOFT;
    float4 tint : TINT;
    float2 streak : STREAK;
    float radius : RADIUS;
    float lump : LUMP;
    float spin : SPIN;
    float ball : BALL;
    float2 world : TEXCOORD1;
};

SpriteOut spriteVertex(SpriteIn s) {
    float2 corner = float2(float(s.vid & 1), float(s.vid >> 1));
    float pixels = s.size * scale;
    // About a 1/125 s exposure, capped so even the fastest grain stays a short smear and never reads as rain.
    float2 travel = s.velocity * 0.008;
    float smear = min(length(travel), s.size * (s.lump > 0.0 ? 1.2 : 2.2));
    float2 streak = smear > 0.25 ? normalize(travel) * smear * scale : float2(0.0, 0.0);
    // A lump's ragged edge reaches past its nominal size.
    float reach = (s.ball > 0.0 || s.lump > 0.0) ? 1.3 : 1.0;
    if (s.ball > 2.5 && festive.x > 0.0) reach = 1.9;
    float extent = max(pixels * reach + length(streak), 2.0);
    SpriteOut o;
    float2 center = s.position / viewSize * 2.0 - 1.0;
    o.position = float4(center + (corner - 0.5) * extent * 2.0 / (viewSize * scale), 0.0, 1.0);
    o.world = s.position + (corner - 0.5) * extent / scale;
    o.coord = float2(corner.x, 1.0 - corner.y);
    o.streak = streak / extent;
    o.radius = pixels / extent * 0.5;
    // A streak spreads the same flake over more pixels, so each is fainter.
    o.alpha = s.alpha * min(pixels / 2.0, 1.0) * pixels / max(pixels + length(streak) * 0.6, 0.001);
    o.soft = s.soft;
    o.tint = float4(s.tintColor, s.tintAmount);
    o.lump = s.lump;
    o.spin = s.lump > 0.0 ? time * (s.lump - 0.5) * 9.0 + s.lump * 40.0 : 0.0;
    o.ball = s.ball;
    if (s.ball > 0.0) o.spin = s.angle;
    return o;
}

float4 spriteFragment(SpriteOut i) : SV_Target {
    // Quad coordinates run down the screen; velocities run up.
    float2 p = float2(i.coord.x - 0.5, 0.5 - i.coord.y);
    float2 half_ = i.streak * 0.5;
    float span = dot(half_, half_);
    float t = span > 0.0 ? clamp(dot(p, half_) / span, -1.0, 1.0) : 0.0;
    float2 d = p - half_ * t;
    float r = length(d) / max(i.radius, 0.001);
    if (i.ball > 0.0) {
        [loop]
        for (int k = 0; k < occluderCount; k++) {
            float4 blocker = occluders[k];
            if (i.world.x >= blocker.x && i.world.x < blocker.z && i.world.y >= blocker.y && i.world.y < blocker.w) discard;
        }
        // Light stays at the upper left; only the small dimples turn with the Snowball.
        float2 q = p / max(i.radius, 0.001);
        float aa = max(fwidth(r), 0.008);
        float body = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
        float z = sqrt(saturate(1.0 - dot(q, q)));
        float lit = saturate(dot(float3(q, z), normalize(float3(-0.5, 0.65, 1.0))));
        float3 color = lerp(float3(0.72, 0.80, 0.90), float3(0.985, 0.992, 1.0), 0.4 + 0.6 * lit);
        color = lerp(color, float3(0.64, 0.76, 0.88), smoothstep(0.88, 1.0, r) * 0.3);
        float spin = i.tint.a < 0.0 ? 0.0 : i.spin;
        float c = cos(spin), s = sin(spin);
        float2 turned = float2(c * q.x + s * q.y, -s * q.x + c * q.y);
        float2 cell = floor(turned * 5.0);
        float2 spot = frac(turned * 5.0) - 0.5;
        float dimple = (1.0 - smoothstep(0.04, 0.19, length(spot))) * step(0.73, hash(cell));
        color -= dimple * 0.055 * (1.0 - smoothstep(0.75, 1.0, r));
        float2 detail = q;
        if (i.tint.a < 0.0) {
            float leanC = cos(i.soft), leanS = sin(i.soft);
            detail = float2(leanC * q.x + leanS * q.y, -leanS * q.x + leanC * q.y);
            detail.x *= i.spin;
        }
        // Original procedural Snowman details, fixed in points and antialiased with derivatives.
        // Kind 2 is the middle ball; kind 3 is the head. No time-dependent idle animation.
        if (i.ball > 1.5 && i.ball < 2.5) {
            float buttons = min(length(detail - float2(0.0, 0.35)), min(length(detail - float2(0.0, -0.03)), length(detail - float2(0.0, -0.41))));
            float coal = 1.0 - smoothstep(0.085 - aa, 0.085 + aa, buttons);
            color = lerp(color, float3(0.10, 0.13, 0.17) + lit * 0.055, coal);
            // A broad collar at the head/middle join and a softly rounded hanging end.
            float band = max(abs(detail.x) - 0.66, abs(detail.y - 0.98) - 0.13);
            float2 tailPoint = detail - float2(0.36, 0.61);
            float tail = length(max(abs(tailPoint) - float2(0.105, 0.35), 0.0)) - 0.035;
            float scarf = 1.0 - smoothstep(-aa, aa, min(band, tail));
            float stripe = smoothstep(0.07, 0.09, abs(frac((detail.y + detail.x * 0.16) * 6.0) - 0.5));
            float stitch = sin(detail.x * 95.0 + abs(frac(detail.y * 32.0) - 0.5) * 5.0) * 0.035;
            float3 wool = lerp(float3(0.92, 0.22, 0.22), float3(0.65, 0.045, 0.09), stripe) + stitch;
            color = lerp(color, wool * (0.86 + lit * 0.14), scarf);
            body = max(body, scarf);
        }
        if (i.ball > 2.5) {
            float eyes = min(length(detail - float2(-0.28, 0.26)), length(detail - float2(0.28, 0.26)));
            float coal = 1.0 - smoothstep(0.095 - aa, 0.095 + aa, eyes);
            color = lerp(color, float3(0.09, 0.12, 0.16), coal);
            float glint = min(length(detail - float2(-0.30, 0.29)), length(detail - float2(0.26, 0.29)));
            color = lerp(color, float3(0.7, 0.77, 0.85), (1.0 - smoothstep(0.018, 0.04, glint)) * coal);
            float nx = detail.x + 0.08;
            float noseEdge = max(max(-nx, nx - 0.88), abs(detail.y + 0.10) - 0.17 * (1.0 - nx / 0.88));
            float carrot = 1.0 - smoothstep(-aa, aa, noseEdge);
            float ridges = sin(nx * 38.0) * 0.035;
            color = lerp(color, lerp(float3(0.90, 0.28, 0.035), float3(1.0, 0.61, 0.12), saturate(detail.y * 3.0 + 0.8)) + ridges, carrot);
        }
        if (i.ball > 2.5 && festive.x > 0.0) {
            float2 hat = santaHat(detail);
            float cloth = 1.0 - smoothstep(-aa, aa, hat.y);
            float trim = 1.0 - smoothstep(-aa, aa, hat.x);
            float3 red = lerp(float3(0.62, 0.03, 0.07), float3(0.90, 0.13, 0.15), saturate(0.55 + detail.x * 0.35 + (detail.y - 0.9) * 0.4));
            float worn = max(cloth, trim);
            float3 hatColor = lerp(red, lerp(float3(0.80, 0.85, 0.92), float3(1.0, 1.0, 1.0), saturate(0.7 - hat.x * 3.0)), trim / max(worn, 0.001));
            float covered = max(body, worn);
            // Past the ball's edge only the hat shows, so none of the snow's colour fringes it.
            color = lerp(color, hatColor, saturate(worn / max(covered, 0.001)));
            body = covered;
        }
        // A soft bite heals in place without changing the Snowman's snow area.
        if (i.tint.a < 0.0 && i.lump > 0.0) {
            float dentRadius = i.tint.z * i.lump;
            float bite = 1.0 - smoothstep(dentRadius * 0.45, dentRadius, length(q - i.tint.xy));
            color = lerp(color, float3(0.48, 0.59, 0.72), bite * i.lump * 0.65);
            body *= 1.0 - bite * i.lump * 0.7;
        }
        float2 contact = float2(q.x / 0.9, (q.y + 0.97) / 0.16);
        float shadow = exp(-dot(contact, contact) * 2.0) * 0.2 * (1.0 - body);
        float a = (body + shadow) * i.alpha;
        if (a < 0.002) discard;
        float3 rgb = (color * body + float3(0.45, 0.55, 0.68) * shadow) * light.rgb * i.alpha;
        return float4(rgb, a);
    }
    float shading = 0.0;
    if (i.lump > 0.0) {
        float angle = atan2(d.y, d.x) + i.spin;
        r /= 1.0 + 0.14 * sin(3.0 * angle) + 0.08 * sin(5.0 * angle + i.lump * 21.0) + 0.05 * sin(2.0 * angle + i.lump * 9.0);
        shading = saturate(dot(d / max(i.radius, 0.001), float2(0.45, -0.6))) * 0.4;
    }
    // Brighter at the head, where the flake is now, than at the tail, where it was.
    float head = span > 0.0 ? 0.6 + 0.4 * pow(t * 0.5 + 0.5, 1.5) : 1.0;
    float a = (1.0 - smoothstep(lerp(0.6, 0.0, i.soft), 1.0, r)) * i.alpha * head;
    if (a < 0.002) discard;
    float3 core = float3(0.965, 0.975, 0.995);
    float3 edge = float3(0.62, 0.67, 0.77);
    float3 color = lerp(core, edge, saturate(smoothstep(0.55, 1.0, r) * 0.4 + shading));
    color = lerp(color, i.tint.rgb, i.tint.a) * light.rgb;
    return float4(color * a, a);
}

struct PileOut {
    float4 position : SV_Position;
    float2 local : TEXCOORD0;
};

PileOut pileVertex(uint vid : SV_VertexID) {
    float2 corner = float2(float(vid & 1), float(vid >> 1));
    float2 p = float2(corner.x * float(columnCount) * columnWidth, lerp(pileBottom, pileTop, corner.y));
    PileOut o;
    o.position = float4((p + origin) / viewSize * 2.0 - 1.0, 0.0, 1.0);
    o.local = p;
    return o;
}

float heightAt(int start, float x) {
    float f = x / columnWidth - 0.5;
    float base = floor(f);
    int i = clamp(int(base), 0, columnCount - 1);
    int j = min(i + 1, columnCount - 1);
    return lerp(heights[start + i], heights[start + j], saturate(f - base));
}

float4 pileFragment(PileOut i) : SV_Target {
    float2 world = i.local + origin;
    [loop]
    for (int k = 0; k < occluderCount; k++) {
        float4 o = occluders[k];
        if (world.x >= o.x && world.x < o.z && world.y >= o.y && world.y < o.w) discard;
    }

    float x = i.local.x;
    float level = heightAt(heightOffset, x);
    float bed = heightAt(heightOffset + columnCount, x);
    float depth = level - i.local.y;
    float coverage = saturate(depth * scale + 0.5)
        * saturate((i.local.y - bed) * scale + 0.5)
        * saturate((level - bed) / 0.75);
    if (coverage <= 0.0) discard;

    float slope = (heightAt(heightOffset, x + 2.0) - heightAt(heightOffset, x - 2.0)) * 0.25;
    float lit = dot(normalize(float2(-slope, 1.0)), normalize(float2(-0.5, 1.0)));

    float3 shadow = lerp(float3(0.72, 0.78, 0.88), shadowTint.rgb, shadowTint.a);
    float3 surface = lerp(float3(0.925, 0.94, 0.965), min(shadowTint.rgb * 1.18, float3(1.0, 1.0, 1.0)), shadowTint.a * 0.2);
    float shade = (1.0 - exp(-depth / 30.0)) * 0.32 + (1.0 - lit) * 0.6 * exp(-depth / 5.0);
    float3 color = lerp(surface, shadow, saturate(shade));
    color = lerp(color, float3(0.975, 0.982, 0.995), exp(-depth * 0.9) * 0.6);
    color += (hash(floor(i.position.xy)) - 0.5) * 0.02;

    float seed = hash(floor(i.position.xy * 0.5) + 31.7);
    if (seed > 0.992) {
        float twinkle = pow(saturate(sin(time * (0.6 + seed * 1.8) + seed * 90.0)), 28.0);
        color = lerp(color, float3(1.0, 1.0, 1.0), twinkle * exp(-depth / 7.0));
    }

    color *= light.rgb;
    return float4(color * coverage, coverage);
}

// The Snowplough uses the same constants: origin is its back, pileTop its direction,
// pileBottom distance travelled, columnWidth the snow at the blade, time its running time,
// and columnCount its kind (0 = blade, 1 = rotary blower).
struct PloughOut {
    float4 position : SV_Position;
    float2 local : TEXCOORD0;
};

PloughOut ploughVertex(uint id : SV_VertexID) {
    float2 corner = float2(float(id & 1), float(id >> 1));
    PloughOut o;
    o.local = lerp(float2(-16.0, -5.0), float2(220.0, max(135.0, columnWidth + 60.0)), corner);
    float2 world = origin + float2(o.local.x * pileTop, o.local.y);
    o.position = float4(world / viewSize * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

float ploughBox(float2 p, float2 center, float2 halfSize, float radius) {
    float2 q = abs(p - center) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float ploughLine(float2 p, float2 a, float2 b) {
    float2 d = b - a;
    return length(p - a - d * saturate(dot(p - a, d) / dot(d, d)));
}

void ploughPaint(inout float4 canvas, float3 color, float distance, float opacity) {
    float aa = max(fwidth(distance), 0.55);
    float alpha = (1.0 - smoothstep(-aa, aa, distance)) * opacity;
    canvas = float4(color * alpha + canvas.rgb * (1.0 - alpha), alpha + canvas.a * (1.0 - alpha));
}

// The same with an edge of a fixed width, for shapes repeated in cells: derivatives jump where one cell meets the next.
void cellPaint(inout float4 canvas, float3 color, float distance, float opacity) {
    float alpha = (1.0 - smoothstep(-0.6, 0.6, distance)) * opacity;
    canvas = float4(color * alpha + canvas.rgb * (1.0 - alpha), alpha + canvas.a * (1.0 - alpha));
}

// A small red bow around the origin: two loops, two tails and a knot.
void festiveBow(inout float4 canvas, float2 p, float size) {
    p /= size;
    float2 q = float2(abs(p.x), p.y);
    float tails = ploughLine(q, float2(0.6, -0.5), float2(3.6, -6.4)) - 1.15;
    cellPaint(canvas, float3(0.66, 0.03, 0.08), tails * size, 1.0);
    float loops = max(abs(q.y - q.x * 0.12) - (0.9 + q.x * 0.52), q.x - 5.6);
    loops = max(loops, length(q - float2(3.0, 0.2)) - 3.5);
    cellPaint(canvas, lerp(float3(0.72, 0.04, 0.09), float3(0.95, 0.17, 0.19), saturate(0.4 + q.y * 0.25)), loops * size, 1.0);
    cellPaint(canvas, float3(0.80, 0.07, 0.12), (length(p) - 1.6) * size, 1.0);
}

float4 ploughFragment(PloughOut i) : SV_Target {
    float2 p = i.local;
    float4 color = 0.0;
    // Soft shadow, then the dark capsule-shaped tracks.
    float shadow = saturate(1.0 - length((p - float2(58.0, 0.0)) / float2(65.0, 4.0)));
    color = float4(float3(0.045, 0.06, 0.09) * shadow * 0.23, shadow * 0.23);
    float tracks = ploughBox(p, float2(52.0, 8.5), float2(48.0, 8.5), 8.5);
    ploughPaint(color, float3(0.13, 0.15, 0.18), tracks, 1.0);
    float tread = abs(ploughBox(p, float2(52.0, 8.5), float2(46.5, 7.0), 7.0)) - 0.8;
    // The tread advances along both straight runs and around their curved ends.
    float2 end = p - float2(clamp(p.x, 12.5, 91.5), 8.5);
    float along = p.y > 8.5 ? p.x : 184.0 - p.x;
    if (p.x < 12.5) along = 184.0 + (atan2(end.y, -end.x) + 1.5708) * 7.0;
    if (p.x > 91.5) along = 91.5 + (1.5708 - atan2(end.y, end.x)) * 7.0;
    float dash = step(0.55, frac((along - pileBottom) / 7.0));
    ploughPaint(color, float3(0.38, 0.41, 0.46), tread, dash * 0.65);
    [unroll]
    for (int k = 0; k < 5; k++) {
        float2 wheel = p - float2(14.0 + float(k) * 19.0, 8.5);
        ploughPaint(color, float3(0.23, 0.26, 0.30), length(wheel) - 5.5, 1.0);
        float spin = -pileBottom / 5.5;
        float spoke = abs(dot(wheel, float2(cos(spin), sin(spin)))) - 0.8;
        ploughPaint(color, float3(0.45, 0.49, 0.54), max(spoke, length(wheel) - 4.6), 1.0);
        ploughPaint(color, float3(0.15, 0.17, 0.20), length(wheel) - 1.3, 1.0);
    }
    float3 yellow = lerp(float3(0.91, 0.61, 0.0), float3(1.0, 0.83, 0.25), saturate((p.y - 17.0) / 48.0));
    ploughPaint(color, yellow, ploughBox(p, float2(53.0, 29.0), float2(45.0, 12.5), 5.0), 1.0);
    ploughPaint(color, yellow, ploughBox(p, float2(36.0, 54.0), float2(22.0, 15.0), 6.0), 1.0);
    float window = ploughBox(p, float2(36.0, 55.5), float2(16.0, 8.5), 3.0);
    ploughPaint(color, lerp(float3(0.42, 0.69, 0.87), float3(0.70, 0.87, 0.98), saturate(p.y / 70.0)), window, 1.0);
    float highlight = max(abs(p.x + p.y * 0.6 - 61.0) - 2.5, window);
    ploughPaint(color, 1.0, highlight, 0.5);
    ploughPaint(color, float3(0.95, 0.70, 0.07), ploughBox(p, float2(78.0, 25.0), float2(14.0, 4.0), 0.0), 1.0);
    float stripe = step(0.55, frac((p.x + p.y * 0.6) / 9.0));
    ploughPaint(color, float3(0.16, 0.18, 0.21), ploughBox(p, float2(78.0, 25.0), float2(14.0, 4.0), 0.0), stripe);
    ploughPaint(color, float3(0.30, 0.33, 0.37), ploughBox(p, float2(68.5, 47.0), float2(2.5, 8.0), 0.8), 1.0);
    ploughPaint(color, float3(0.21, 0.24, 0.28), ploughBox(p, float2(68.5, 55.0), float2(4.0, 1.5), 0.8), 1.0);
    if (festive.x > 0.0) {
        // A wreath with a red bow hangs on its side.
        float2 w = p - float2(28.0, 29.0);
        float leaves = abs(length(w) - 7.4) - 2.5 - 0.6 * sin(atan2(w.y, w.x) * 13.0);
        ploughPaint(color, lerp(float3(0.05, 0.27, 0.13), float3(0.16, 0.50, 0.24), saturate(0.5 + (w.y - w.x) * 0.06)), leaves, 1.0);
        float turn = (floor(atan2(w.y, w.x) * 7.0 / 6.2831853) + 0.5) * 6.2831853 / 7.0;
        cellPaint(color, float3(0.88, 0.10, 0.13), length(w - float2(cos(turn), sin(turn)) * 7.4) - 1.1, 1.0);
        festiveBow(color, w - float2(0.0, -8.2), 0.75);
    }
    // A 1.6 Hz beacon with a warm halo.
    float on = step(0.0, sin(time * 10.053096));
    float glow = exp(-dot(p - float2(36.0, 73.0), p - float2(36.0, 73.0)) / 110.0) * on * 0.34;
    color = float4(float3(1.0, 0.48, 0.08) * glow + color.rgb * (1.0 - glow), glow + color.a * (1.0 - glow));
    float beacon = max(length(p - float2(36.0, 72.0)) - 4.5, 70.0 - p.y);
    ploughPaint(color, lerp(float3(0.63, 0.32, 0.10), float3(1.0, 0.55, 0.11), on), beacon, 1.0);
    if (columnCount == 1) {
        // A half-round orange auger; the diagonal spiral turns as the tracks move.
        float2 auger = p - float2(110.0, 14.0);
        float housing = max(length(float2(max(auger.x, 0.0), auger.y)) - 16.0, -6.0 - auger.x);
        ploughPaint(color, float3(0.85, 0.33, 0.12), housing, 1.0);
        float inside = max(length(auger) - 13.0, -auger.x);
        float spiral = abs(frac((auger.y + auger.x * 0.75 + pileBottom * 3.0 / 7.0) / 12.0) - 0.5) * 12.0 - 1.25;
        ploughPaint(color, float3(0.54, 0.18, 0.055), max(inside, spiral), 1.0);
        // A 42 pt yellow chute rises from the front of the body to an orange rim.
        float chuteX = 84.0 + (p.y - 37.0) / 42.0 * 2.0;
        float chute = max(abs(p.x - chuteX) - 6.0, max(37.0 - p.y, p.y - 79.0));
        ploughPaint(color, yellow, chute, 1.0);
        float2 rim = (p - float2(86.0, 81.0)) / float2(9.0, 4.0);
        ploughPaint(color, float3(0.85, 0.33, 0.12), (length(rim) - 1.0) * 4.0, 1.0);
        float2 opening = (p - float2(86.0, 81.0)) / float2(6.0, 2.4);
        ploughPaint(color, float3(0.36, 0.14, 0.06), (length(opening) - 1.0) * 2.4, 1.0);
    } else {
        ploughPaint(color, float3(0.28, 0.31, 0.35), ploughLine(p, float2(96.0, 25.0), float2(110.0, 6.0)) - 2.0, 1.0);
        // A bowed orange blade with a straight grey cutting edge.
        float v = saturate((p.y - 1.0) / 30.0);
        float right = 124.0 - 2.0 * v - 14.0 * v * v;
        float left = 110.0 - 2.0 * v;
        float blade = max(max(left - p.x, p.x - right), max(1.0 - p.y, p.y - 31.0));
        ploughPaint(color, lerp(float3(0.72, 0.22, 0.06), float3(0.98, 0.43, 0.13), saturate((p.x - left) / 12.0)), blade, 1.0);
        ploughPaint(color, float3(0.63, 0.68, 0.73), ploughBox(p, float2(117.0, 2.5), float2(8.0, 1.5), 0.4), 1.0);
    }
    // Small grey exhaust puffs drift back. They are part of this one quad, with no snow area.
    [unroll]
    for (int smoke = 0; smoke < 4; smoke++) {
        float age = frac(time * 0.9 + float(smoke) * 0.25);
        float2 center = float2(68.5 - age * 28.0, 58.0 + age * 58.0);
        float radius = 2.5 + age * 6.0;
        float d = length(p - center) / radius;
        float a = (1.0 - smoothstep(0.25, 1.0, d)) * (1.0 - age) * 0.28 * smoothstep(0.0, 0.1, age);
        color = float4(float3(0.60, 0.65, 0.71) * a + color.rgb * (1.0 - a), a + color.a * (1.0 - a));
    }
    return color;
}

// Yeti borrows origin = feet, pileTop = facing, pileBottom = seconds in this pose,
// time = visit seconds, columnCount = YetiState (arrive, wind-up, kick, cheer, confused, leave).
// It has no instance sprites or hit region; the whole visitor is this one quad.
PloughOut yetiVertex(uint id : SV_VertexID) {
    float2 corner = float2(float(id & 1), float(id >> 1));
    PloughOut o;
    o.local = lerp(float2(-74.0, -6.0), float2(83.0, 148.0), corner);
    float2 world = origin + float2(o.local.x * pileTop, o.local.y);
    o.position = float4(world / viewSize * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

float yetiEllipse(float2 p, float2 center, float2 radii) {
    return (length((p - center) / radii) - 1.0) * min(radii.x, radii.y);
}

float yetiFur(float2 p, float2 center, float2 radii) {
    float2 q = (p - center) / radii;
    float angle = atan2(q.y, q.x);
    float fringe = 0.8 * sin(angle * 17.0) + 0.45 * sin(angle * 29.0 + 0.6);
    return (length(q) - 1.0) * min(radii.x, radii.y) - fringe;
}

float yetiLimb(float2 p, float2 a, float2 b, float radius) {
    return ploughLine(p, a, b) - radius - 0.65 * sin(p.x * 1.7) - 0.4 * sin(p.y * 2.1);
}

float4 yetiFragment(PloughOut i) : SV_Target {
    bool walking = columnCount == 0 || columnCount == 5;
    bool winding = columnCount == 1;
    bool kicking = columnCount == 2;
    bool cheering = columnCount == 3;
    bool confused = columnCount == 4;
    float gait = time * 7.5;
    float bob = walking ? 1.8 + 1.8 * sin(gait * 2.0) : 0.0;
    float2 p = i.local - float2(0.0, bob);
    float4 color = 0.0;
    float shadow = exp(-dot(i.local / float2(36.0, 4.0), i.local / float2(36.0, 4.0))) * 0.22;
    color = float4(float3(0.25, 0.32, 0.42) * shadow, shadow);
    // White crown and cool shaded underside, with the same soft edge on every furry part.
    float3 fur = lerp(float3(0.788, 0.847, 0.918), 1.0, saturate(0.15 + p.y / 125.0));
    float3 sole = float3(0.47, 0.58, 0.68);
    float3 ink = float3(0.12, 0.19, 0.25);
    float rearAngle = walking ? -sin(gait) * 0.48 : -0.08;
    float frontAngle = walking ? sin(gait) * 0.48 : 0.08;
    if (winding) frontAngle = lerp(0.08, -0.85, smoothstep(0.0, 0.45, pileBottom));
    if (kicking) frontAngle = lerp(-0.85, 1.45, smoothstep(0.0, 0.18, pileBottom));
    if (cheering) frontAngle = lerp(1.45, 0.08, smoothstep(0.0, 0.2, pileBottom));
    float2 rearFoot = float2(-12.0, 31.0) + float2(sin(rearAngle), -cos(rearAngle)) * 23.0;
    float2 frontFoot = float2(12.0, 31.0) + float2(sin(frontAngle), -cos(frontAngle)) * 23.0;
    ploughPaint(color, fur * 0.95, yetiLimb(p, float2(-12.0, 31.0), rearFoot, 9.0), 1.0);
    ploughPaint(color, sole, yetiEllipse(p, rearFoot + float2(3.0, -4.0), float2(12.0, 4.0)), 1.0);
    // The far arm swings opposite its leg; cheering lifts both hands above the head.
    float swing = walking ? sin(gait) * 10.0 : 0.0;
    float2 rearHand = float2(-34.0 - swing * 0.3, 51.0 + swing);
    float2 frontHand = float2(34.0 + swing * 0.3, 51.0 - swing);
    if (winding || kicking) frontHand = float2(39.0, 73.0);
    if (confused) {
        rearHand = float2(-40.0, 87.0);
        frontHand = float2(40.0, 87.0);
    }
    if (cheering) {
        rearHand = float2(-39.0, 115.0 + sin(time * 13.0) * 3.0);
        frontHand = float2(39.0, 115.0 - sin(time * 13.0) * 3.0);
    }
    ploughPaint(color, fur * 0.95, yetiLimb(p, float2(-23.0, 77.0), rearHand, 8.0), 1.0);
    ploughPaint(color, fur, yetiFur(p, float2(0.0, 58.0), float2(30.0, 38.0)), 1.0);
    // A faint belly highlight keeps the body round without adding another outline.
    ploughPaint(color, 1.0, yetiEllipse(p, float2(4.0, 60.0), float2(21.0, 27.0)), 0.17);
    ploughPaint(color, fur, yetiLimb(p, float2(12.0, 31.0), frontFoot, 9.5), 1.0);
    ploughPaint(color, sole, yetiEllipse(p, frontFoot + float2(4.0, -4.0), float2(13.0, 4.0)), 1.0);
    ploughPaint(color, fur, yetiLimb(p, float2(23.0, 77.0), frontHand, 8.5), 1.0);
    ploughPaint(color, fur, yetiFur(p, float2(4.0, 106.0), float2(21.0, 19.0)), 1.0);
    ploughPaint(color, float3(0.72, 0.81, 0.86), yetiEllipse(p, float2(10.0, 105.5), float2(15.0, 13.5)), 1.0);
    if (festive.x > 0.0) {
        float2 hat = santaHat((p - float2(3.0, 104.5)) / 21.0) * 21.0;
        ploughPaint(color, lerp(float3(0.62, 0.03, 0.07), float3(0.90, 0.13, 0.15), saturate(0.4 + p.x / 45.0)), hat.y, 1.0);
        ploughPaint(color, float3(1.0, 1.0, 1.0), hat.x - 0.5 * sin(p.x * 1.4) * sin(p.y * 1.7), 1.0);
    }
    float blink = 1.0 - smoothstep(0.015, 0.09, abs(fmod(time + 1.35, 5.6) - 2.8));
    float eyeHeight = lerp(2.6, 0.35, blink);
    ploughPaint(color, ink, yetiEllipse(p, float2(3.5, 110.0), float2(2.0, eyeHeight)), 1.0);
    ploughPaint(color, ink, yetiEllipse(p, float2(16.0, 110.0), float2(2.0, eyeHeight)), 1.0);
    float brow = confused ? 3.0 : (winding ? -1.0 : 0.5);
    ploughPaint(color, sole, ploughLine(p, float2(0.5, 115.0), float2(6.0, 115.0 + brow)) - 0.8, 1.0);
    ploughPaint(color, sole, ploughLine(p, float2(13.5, 115.0 + brow), float2(19.0, 115.0)) - 0.8, 1.0);
    bool openMouth = winding || kicking || cheering;
    float2 mouthRadii = openMouth ? float2(5.5, 5.0) : (confused ? float2(2.5, 3.0) : float2(4.0, 1.2));
    ploughPaint(color, ink, yetiEllipse(p, float2(10.0, 99.5), mouthRadii), 1.0);
    if (openMouth) {
        ploughPaint(color, 1.0, ploughBox(p, float2(7.5, 102.0), float2(1.2, 1.8), 0.5), 1.0);
        ploughPaint(color, 1.0, ploughBox(p, float2(12.5, 102.0), float2(1.2, 1.8), 0.5), 1.0);
    }
    if (confused) {
        // A small hand-drawn question mark is decorative and carries no snow area.
        float2 q = p - float2(39.0, 130.0);
        float question = max(abs(length(q - float2(0.0, 4.0)) - 4.5) - 1.0, -q.y);
        question = min(question, ploughLine(q, float2(4.0, 2.0), float2(0.0, -2.0)) - 1.0);
        question = min(question, ploughLine(q, float2(0.0, -2.0), float2(0.0, -4.0)) - 1.0);
        question = min(question, length(q - float2(0.0, -8.0)) - 1.3);
        ploughPaint(color, sole, question, smoothstep(0.05, 0.3, pileBottom));
    }
    return color;
}

// The decorations below borrow the constants too: origin is the lower left corner of their quad, columnWidth and
// pileTop its width and height. They glow by themselves, so the hour's light doesn't dim their lamps.
struct DecorOut {
    float4 position : SV_Position;
    float2 local : TEXCOORD0;
    float2 world : TEXCOORD1;
};

DecorOut decorVertex(uint id : SV_VertexID) {
    float2 corner = float2(float(id & 1), float(id >> 1));
    DecorOut o;
    o.local = corner * float2(columnWidth, pileTop);
    o.world = origin + o.local;
    o.position = float4(o.world / viewSize * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

// Windows are in front of every decoration.
void behindWindows(float2 world) {
    [loop]
    for (int k = 0; k < occluderCount; k++) {
        float4 o = occluders[k];
        if (world.x >= o.x && world.x < o.z && world.y >= o.y && world.y < o.w) discard;
    }
}

float3 lampColor(float index) {
    float kind = floor(frac(index * 0.2 + 0.01) * 5.0);
    if (kind < 0.5) return float3(1.00, 0.20, 0.18);
    if (kind < 1.5) return float3(1.00, 0.76, 0.22);
    if (kind < 2.5) return float3(0.22, 0.86, 0.38);
    if (kind < 3.5) return float3(0.30, 0.60, 1.00);
    return float3(1.00, 0.42, 0.78);
}

// Each lamp breathes at its own slow pace. The paces are whole turns of the clock's 1000 seconds, so its wrap never shows.
float lampLevel(float index) {
    float seed = hash(float2(index * 0.37 + 1.7, index * 0.11 + 5.3));
    float turns = 90.0 + floor(seed * 170.0);
    return lerp(1.0, 0.58 + 0.42 * sin(time * 0.0062831853 * turns + seed * 40.0), festive.y);
}

void glow(inout float4 canvas, float3 color, float strength) {
    strength = saturate(strength);
    canvas = float4(color * strength + canvas.rgb * (1.0 - strength), strength + canvas.a * (1.0 - strength));
}

float4 lightsFragment(DecorOut i) : SV_Target {
    behindWindows(i.world);
    float swags = max(1.0, round(columnWidth / 190.0));
    float swag = columnWidth / swags;
    float top = pileTop - 3.0;
    float x = i.local.x;
    float y = i.local.y;
    float4 color = 0.0;
    float u = frac(x / swag);
    // The cord hangs in even curves between the bows.
    float hang = 21.0 * 4.0 * u * (1.0 - u);
    float slope = 21.0 * 4.0 * (1.0 - 2.0 * u) / swag;
    float cord = abs(y - (top - hang)) / sqrt(1.0 + slope * slope) - 1.0;
    cellPaint(color, float3(0.06, 0.20, 0.12), cord, 1.0);
    const float LAMPS = 7.0;
    float spacing = swag / LAMPS;
    float nearest = floor(x / spacing);
    [unroll]
    for (int k = -1; k <= 1; k++) {
        float index = nearest + float(k);
        if (index < 0.0 || index > swags * LAMPS - 0.5) continue;
        float center = (index + 0.5) * spacing;
        float v = frac(center / swag);
        float2 p = float2(x - center, y - (top - 21.0 * 4.0 * v * (1.0 - v)));
        float level = lampLevel(index);
        float3 lamp = lampColor(index);
        float2 fromLamp = p - float2(0.0, -8.5);
        glow(color, lamp, exp(-dot(fromLamp, fromLamp) / 85.0) * 0.55 * level);
        cellPaint(color, float3(0.07, 0.23, 0.14), ploughBox(p, float2(0.0, -2.2), float2(2.0, 2.4), 0.7), 1.0);
        // A teardrop: round near the socket, narrowing to its tip.
        float2 q = p - float2(0.0, -8.0);
        float bulb = (length(q / float2(q.y > 0.0 ? 3.7 : lerp(3.7, 2.2, saturate(-q.y / 6.5)), q.y > 0.0 ? 3.8 : 6.6)) - 1.0) * 3.2;
        cellPaint(color, lerp(lamp * 0.42, lerp(lamp, float3(1.0, 1.0, 1.0), 0.18), level), bulb, 1.0);
        glow(color, float3(1.0, 1.0, 1.0), exp(-dot(q - float2(-1.0, 1.0), q - float2(-1.0, 1.0)) / 2.6) * (0.25 + 0.6 * level));
    }
    float knot = round(x / swag) * swag;
    festiveBow(color, float2(x - knot, y - (top - 3.0)), 1.35);
    return color * festive.z;
}

void present(inout float4 canvas, float2 p, float2 size, float3 paper, float3 ribbon) {
    float2 center = float2(0.0, size.y);
    float box = ploughBox(p, center, size, 1.2);
    cellPaint(canvas, lerp(paper * 0.72, paper, saturate(0.5 + (p.y - p.x) / (size.x + size.y))), box, 1.0);
    cellPaint(canvas, ribbon, max(abs(p.x) - 1.7, box), 1.0);
    cellPaint(canvas, paper * 0.88, ploughBox(p, float2(0.0, size.y * 2.0 - 1.2), float2(size.x + 1.3, 2.3), 0.8), 1.0);
    cellPaint(canvas, ribbon, ploughBox(p, float2(0.0, size.y * 2.0 - 1.2), float2(1.7, 2.3), 0.2), 1.0);
    float2 q = float2(abs(p.x), p.y - size.y * 2.0 - 1.0);
    cellPaint(canvas, ribbon * 0.92, abs(yetiEllipse(q, float2(3.4, 1.9), float2(3.0, 1.9))) - 0.8, 1.0);
}

float4 treeFragment(DecorOut i) : SV_Target {
    behindWindows(i.world);
    // The trunk stands in the middle of the quad, on the Ground.
    float2 p = i.local - float2(columnWidth * 0.5, 0.0);
    float4 color = 0.0;
    float2 g = (p - float2(0.0, 92.0)) / float2(62.0, 84.0);
    glow(color, float3(1.0, 0.78, 0.42), exp(-dot(g, g) * 1.3) * (0.15 + 0.03 * sin(time * 0.0062831853 * 60.0) * festive.y));
    cellPaint(color, float3(0.31, 0.19, 0.12), ploughBox(p, float2(0.0, 12.0), float2(6.5, 13.0), 1.0), 1.0);
    // Four tiers of boughs from the lowest up, each hanging over the one below, with snow along its ragged hem.
    [loop]
    for (int tier = 0; tier < 4; tier++) {
        float t = float(tier);
        float base = 22.0 + t * 34.0;
        float rise = 66.0 - t * 5.0;
        float halfWidth = 64.0 - t * 13.5;
        float up = saturate((p.y - base) / rise);
        // The hem curves up towards its ends, in soft points.
        float side = abs(p.x) / halfWidth;
        float hem = base + side * side * 7.0 + 2.6 * abs(sin(p.x * 0.21 + t * 1.3)) - 2.0;
        float edge = halfWidth * pow(1.0 - up, 1.18) + 0.8 * sin(p.y * 0.9 + t);
        float boughs = max((abs(p.x) - edge) * 0.82, hem - p.y);
        boughs = max(boughs, p.y - base - rise);
        float3 green = lerp(float3(0.03, 0.22, 0.13), float3(0.12, 0.44, 0.23), saturate(0.32 + up * 0.55 - p.x / halfWidth * 0.32));
        green *= 0.94 + 0.10 * sin(p.x * 1.3 + p.y * 0.55) * sin(p.y * 0.9 - p.x * 0.4);
        // The tier above shades the top of this one.
        green *= lerp(1.0, 0.72, smoothstep(0.35, 0.62, up) * (tier < 3 ? 1.0 : 0.0));
        cellPaint(color, green * light.rgb, boughs, 1.0);
        float drift = max(boughs, p.y - hem - 3.4 - 1.6 * sin(p.x * 0.33 + t * 2.1));
        cellPaint(color, lerp(float3(0.80, 0.87, 0.95), float3(0.98, 0.99, 1.0), saturate((p.y - hem) / 3.5)) * light.rgb, drift, 0.95);
        // Baubles and lamps in a sagging row across the tier.
        [loop]
        for (int k = 0; k < 5; k++) {
            if (tier == 3 && (k == 0 || k == 4)) continue;
            float across = (float(k) - 2.0) * 0.32;
            float2 at = float2(across * halfWidth + (tier % 2 == 0 ? 0.0 : 2.0), base + 13.0 + across * across * 9.0);
            float index = t * 5.0 + float(k) * 3.0 + 2.0;
            float3 lamp = lampColor(index);
            float level = lampLevel(index + 100.0);
            float2 d = p - at;
            if ((k + tier) % 2 == 0) {
                glow(color, lamp, exp(-dot(d, d) / 46.0) * 0.6 * level);
                cellPaint(color, lerp(lamp * 0.5, lerp(lamp, float3(1.0, 1.0, 1.0), 0.35), level), length(d) - 2.3, 1.0);
            } else {
                float3 bauble = (k + tier * 2) % 3 == 0 ? float3(0.93, 0.68, 0.20) : float3(0.80, 0.09, 0.13);
                float round_ = length(d) - 4.1;
                cellPaint(color, lerp(bauble * 0.55, bauble, saturate(0.6 + (d.y - d.x) * 0.13)), round_, 1.0);
                cellPaint(color, float3(1.0, 1.0, 1.0), length(d - float2(-1.4, 1.5)) - 0.9, 0.75);
            }
        }
    }
    // A gold star on top.
    float2 s = p - float2(0.0, 178.0);
    float shine = 0.42 + 0.10 * sin(time * 0.0062831853 * 150.0) * festive.y;
    glow(color, float3(1.0, 0.84, 0.42), exp(-dot(s, s) / 150.0) * shine);
    float turn = atan2(s.x, s.y);
    float ray = abs(frac(turn * 5.0 / 6.2831853 + 0.5) - 0.5) * 6.2831853 / 5.0;
    float2 folded = length(s) * float2(sin(ray), cos(ray));
    float star = dot(folded - float2(0.0, 12.0), normalize(float2(9.2, 3.05)));
    cellPaint(color, lerp(float3(0.95, 0.66, 0.14), float3(1.0, 0.92, 0.56), saturate(0.5 + (s.y - s.x) / 16.0)), star, 1.0);
    // Tall enough to show over the snow they stand in.
    present(color, p - float2(-49.0, 0.0), float2(14.0, 17.0), float3(0.80, 0.12, 0.16), float3(1.0, 0.84, 0.42));
    present(color, p - float2(47.0, 0.0), float2(12.5, 21.0), float3(0.16, 0.42, 0.72), float3(0.95, 0.96, 1.0));
    present(color, p - float2(-22.0, 0.0), float2(9.5, 14.0), float3(0.17, 0.52, 0.31), float3(0.90, 0.16, 0.18));
    return color * festive.z;
}

// Santa borrows origin = the sleigh's runners, pileTop = facing, pileBottom = climb in radians, time = flight seconds.
PloughOut santaVertex(uint id : SV_VertexID) {
    float2 corner = float2(float(id & 1), float(id >> 1));
    PloughOut o;
    o.local = lerp(float2(-190.0, -42.0), float2(196.0, 74.0), corner);
    float c = cos(pileBottom), s = sin(pileBottom);
    float2 turned = float2(c * o.local.x - s * o.local.y, s * o.local.x + c * o.local.y);
    float2 world = origin + float2(turned.x * pileTop, turned.y);
    o.position = float4(world / viewSize * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

void reindeer(inout float4 canvas, float2 p, float phase, bool lead) {
    float3 coat = float3(0.52, 0.33, 0.20);
    float3 dark = float3(0.30, 0.19, 0.13);
    float gallop = sin(phase);
    p.y -= gallop * 1.2;
    [loop]
    for (int leg = 0; leg < 4; leg++) {
        bool rear = leg < 2;
        float swing = sin(phase + (rear ? 2.6 : 0.0) + float(leg % 2) * 0.7);
        float2 hip = float2(rear ? -8.5 : 8.0, -2.5);
        float2 knee = hip + float2(swing * 5.0 + (rear ? -1.0 : 2.0), -6.5);
        float2 hoof = knee + float2(swing * 4.0 - 2.5, -6.0 + abs(swing) * 1.5);
        float3 shade = coat * (leg % 2 == 0 ? 0.74 : 0.95);
        cellPaint(canvas, shade, ploughLine(p, hip, knee) - 1.7, 1.0);
        cellPaint(canvas, shade, ploughLine(p, knee, hoof) - 1.15, 1.0);
        cellPaint(canvas, dark, length(p - hoof) - 1.5, 1.0);
    }
    cellPaint(canvas, float3(0.95, 0.92, 0.88), yetiEllipse(p, float2(-13.0, 3.2), float2(2.8, 2.0)), 1.0);
    cellPaint(canvas, coat, yetiEllipse(p, float2(0.0, 0.0), float2(13.0, 6.0)), 1.0);
    cellPaint(canvas, float3(0.80, 0.66, 0.52), yetiEllipse(p, float2(1.0, -3.6), float2(8.5, 2.0)), 0.55);
    cellPaint(canvas, coat, ploughLine(p, float2(9.0, 2.5), float2(15.5, 12.0)) - 3.3, 1.0);
    // Antlers behind the ears.
    float antler = min(ploughLine(p, float2(15.0, 16.0), float2(11.5, 23.5)), ploughLine(p, float2(11.5, 23.5), float2(13.5, 28.0)));
    antler = min(antler, min(ploughLine(p, float2(13.0, 20.0), float2(8.8, 22.5)), ploughLine(p, float2(16.5, 16.0), float2(18.5, 23.0))));
    antler = min(antler, ploughLine(p, float2(17.6, 20.0), float2(21.6, 23.5)));
    cellPaint(canvas, float3(0.78, 0.64, 0.46), antler - 0.75, 1.0);
    cellPaint(canvas, coat, ploughLine(p, float2(13.5, 14.5), float2(10.0, 16.0)) - 1.2, 1.0);
    cellPaint(canvas, coat, ploughLine(p, float2(16.0, 13.8), float2(22.0, 11.2)) - 3.0, 1.0);
    cellPaint(canvas, float3(0.08, 0.06, 0.06), length(p - float2(17.8, 15.0)) - 0.8, 1.0);
    // A red collar with gold bells.
    cellPaint(canvas, float3(0.82, 0.10, 0.14), ploughLine(p, float2(9.0, 8.0), float2(15.6, 5.0)) - 1.3, 1.0);
    cellPaint(canvas, float3(1.0, 0.80, 0.30), length(p - float2(14.6, 4.4)) - 1.5, 1.0);
    float2 nose = p - float2(24.8, 10.4);
    if (lead) {
        glow(canvas, float3(1.0, 0.20, 0.14), exp(-dot(nose, nose) / 60.0) * (0.62 + 0.14 * sin(time * 5.0)));
        cellPaint(canvas, float3(1.0, 0.16, 0.13), length(nose) - 2.2, 1.0);
        cellPaint(canvas, float3(1.0, 0.85, 0.80), length(nose - float2(0.5, 0.7)) - 0.6, 1.0);
    } else {
        cellPaint(canvas, dark, length(nose) - 1.5, 1.0);
    }
}

float4 santaFragment(PloughOut i) : SV_Target {
    float2 p = i.local;
    float4 color = 0.0;
    // Golden sparkles hang in the air behind the runners and go out one by one.
    float2 cell = floor(float2(p.x + time * 165.0, p.y) / 11.0);
    float2 inCell = frac(float2(p.x + time * 165.0, p.y) / 11.0) - 0.5;
    float seed = hash(cell * 0.173 + 3.1);
    float2 jitter = float2(frac(seed * 7.3), frac(seed * 13.7)) * 0.5 - 0.25;
    float behind = saturate((-p.x - 26.0) / 160.0);
    float spread = 1.0 - smoothstep(0.35, 1.0, abs(p.y - 8.0) / (9.0 + behind * 22.0));
    float there = step(0.52, seed) * step(26.0, -p.x) * spread * pow(1.0 - behind, 1.3);
    float2 d = (inCell - jitter) * 11.0;
    float blink = 0.55 + 0.45 * sin(time * 9.0 + seed * 60.0);
    float sparkle = exp(-dot(d, d) / 1.6) + 0.55 * exp(-abs(d.x) * 1.1 - d.y * d.y * 5.0) + 0.55 * exp(-abs(d.y) * 1.1 - d.x * d.x * 5.0);
    glow(color, lerp(float3(1.0, 0.76, 0.30), float3(1.0, 0.96, 0.82), blink), sparkle * there * blink);
    // Reins run from Santa's hands along the team.
    float reins = min(ploughLine(p, float2(12.0, 25.0), float2(58.0, 17.0)), ploughLine(p, float2(58.0, 17.0), float2(166.0, 19.0)));
    ploughPaint(color, float3(0.36, 0.20, 0.12), reins - 0.55, 1.0);
    // No two reindeer overlap, so each pixel looks at the one it could belong to.
    float place = clamp(floor((p.x - 35.5) / 49.0), 0.0, 2.0);
    if (p.x > 34.0) reindeer(color, p - float2(58.0 + place * 49.0, 14.0 + place), time * 11.0 + place * 1.8, place > 1.5);
    // The sack of presents, then Santa, then the sleigh around them.
    ploughPaint(color, float3(0.86, 0.18, 0.22), ploughBox(p, float2(-27.0, 38.0), float2(5.0, 5.5), 1.0), 1.0);
    ploughPaint(color, float3(1.0, 0.86, 0.45), max(abs(p.x + 27.0) - 0.9, abs(p.y - 38.0) - 5.5), 1.0);
    ploughPaint(color, float3(0.22, 0.55, 0.36), ploughBox(p, float2(-17.0, 39.0), float2(4.0, 6.0), 1.0), 1.0);
    ploughPaint(color, float3(0.53, 0.36, 0.22), yetiEllipse(p, float2(-22.0, 25.0), float2(14.0, 14.0)), 1.0);
    ploughPaint(color, float3(0.40, 0.26, 0.15), ploughLine(p, float2(-32.0, 34.0), float2(-12.0, 34.0)) - 1.5, 0.9);
    float3 coat = lerp(float3(0.66, 0.05, 0.09), float3(0.90, 0.15, 0.17), saturate((p.y - 14.0) / 24.0));
    ploughPaint(color, coat, yetiEllipse(p, float2(0.0, 23.0), float2(11.0, 13.0)), 1.0);
    ploughPaint(color, coat * 0.9, ploughLine(p, float2(1.5, 28.0), float2(11.0, 24.5)) - 3.4, 1.0);
    ploughPaint(color, float3(1.0, 1.0, 1.0), ploughLine(p, float2(9.4, 27.2), float2(8.8, 23.0)) - 1.5, 1.0);
    ploughPaint(color, float3(0.10, 0.12, 0.14), length(p - float2(12.6, 24.6)) - 2.6, 1.0);
    float2 head = p - float2(2.5, 40.0);
    ploughPaint(color, float3(0.98, 0.80, 0.68), length(head) - 7.4, 1.0);
    ploughPaint(color, float3(1.0, 1.0, 1.0), min(yetiEllipse(head, float2(0.8, -6.0), float2(7.4, 6.6)), yetiEllipse(head, float2(-4.6, -1.5), float2(3.6, 5.5))), 1.0);
    ploughPaint(color, float3(1.0, 1.0, 1.0), yetiEllipse(head, float2(4.6, -2.6), float2(3.9, 1.6)), 1.0);
    ploughPaint(color, float3(0.96, 0.58, 0.50), length(head - float2(6.9, -0.4)) - 1.7, 1.0);
    ploughPaint(color, float3(0.13, 0.13, 0.17), length(head - float2(3.8, 2.0)) - 0.85, 1.0);
    float2 hat = santaHat(head / 8.0) * 8.0;
    ploughPaint(color, float3(0.86, 0.11, 0.15), hat.y, 1.0);
    ploughPaint(color, float3(1.0, 1.0, 1.0), hat.x, 1.0);
    // The sleigh's side sweeps up to a high back and a curled front.
    float s = saturate((p.x + 38.0) / 60.0);
    float rim = 17.0 + 15.0 * pow(1.0 - s, 2.6) + 6.0 * pow(s, 5.0);
    float belly = 5.5 + 9.0 * pow(abs(s * 2.0 - 1.0), 5.0);
    float side = max(max(-38.0 - p.x, p.x - 22.0), max(belly - p.y, p.y - rim));
    ploughPaint(color, lerp(float3(0.52, 0.03, 0.08), float3(0.84, 0.12, 0.16), saturate((p.y - 4.0) / 20.0)), side, 1.0);
    ploughPaint(color, float3(1.0, 0.80, 0.34), max(abs(p.y - rim) - 1.3, max(-39.0 - p.x, p.x - 23.0)), 1.0);
    float2 swirl = p - float2(-9.0, 12.0);
    ploughPaint(color, float3(1.0, 0.80, 0.34), abs(length(swirl) - 3.4) - 0.6, 0.9);
    ploughPaint(color, float3(1.0, 0.80, 0.34), min(ploughLine(swirl, float2(5.5, 0.0), float2(14.0, 0.8)), ploughLine(swirl, float2(-5.5, 0.0), float2(-15.0, 1.6))) - 0.6, 0.9);
    // Gold runners curl up in front.
    float3 gold = float3(0.93, 0.70, 0.26);
    ploughPaint(color, gold * 0.8, min(ploughLine(p, float2(-22.0, 0.0), float2(-20.0, 7.0)), ploughLine(p, float2(8.0, 0.0), float2(6.0, 7.0))) - 0.9, 1.0);
    float runner = ploughLine(p, float2(-38.0, 0.0), float2(22.0, 0.0));
    float2 curl = p - float2(22.0, 6.5);
    runner = min(runner, max(abs(length(curl) - 6.5), -curl.x - max(curl.y - 3.0, 0.0) * 2.0));
    ploughPaint(color, gold, runner - 1.2, 1.0);
    // The night dims him a little, as it does the snow.
    color.rgb *= lerp(float3(1.0, 1.0, 1.0), light.rgb, 0.5);
    return color;
}
