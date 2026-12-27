// Maquete da cidade na tela de escolha. O alfa da cor do vértice diz a peça (ver cidade.rs).
#import bevy_pbr::{mesh_view_bindings as vista, forward_io::VertexOutput}
struct Dados { p: vec4<f32>, q: vec4<f32> } // p: aceso, escurecido, amarelo, linhas?; q: quanto as linhas aparecem
@group(#{MATERIAL_BIND_GROUP}) @binding(0) var<uniform> d: Dados;

fn h21(p: vec2<f32>) -> f32 { var q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
fn ruido(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f * f * (3. - 2. * f);
    return mix(mix(h21(i), h21(i + vec2(1., 0.)), u.x), mix(h21(i + vec2(0., 1.)), h21(i + vec2(1., 1.)), u.x), u.y);
}
fn fbm(p: vec2<f32>) -> f32 { return ruido(p) * 0.5 + ruido(p * 2.1 + 7.) * 0.3 + ruido(p * 4.3 + 3.) * 0.2; }

@fragment
fn fragment(in: VertexOutput) -> @location(0) vec4<f32> {
    let e = max(fwidth(in.uv.x), 1e-5);
    let tipo = i32(round(in.color.a * 32.));
    let t = vista::globals.time;
    let fundo = vec3(0.0052, 0.0085, 0.0080);
    let amarelo = vec3(0.92, 0.53, 0.045);
    let sol = normalize(vec3(-0.62, 0.50, 0.60));
    var c = in.color.rgb;
    var a = 1.;
    if tipo == 0 {
        c *= 0.90 + 0.22 * fbm(in.uv * 2.3);
        c *= 1. + 0.60 * d.p.x;
        c = mix(c, amarelo * (0.92 + 0.10 * fbm(in.uv * 5.)), d.p.z);
    } else if tipo == 1 {
        // lado da placa: claro de um lado e escuro do outro, com camadas de terra e o beiço de cima aceso
        let l = dot(normalize(in.world_normal), sol);
        c = mix(c, amarelo, d.p.z) * mix(0.20, 0.52, smoothstep(0.02, 0.07, l));
        c *= 1. - 0.28 * step(0.5, fract(in.uv.y * 3.)) * step(in.uv.y, 0.80);
        c *= 1. + 0.7 * d.p.x;
    } else if tipo == 5 {
        let l = dot(normalize(in.world_normal), sol);
        c *= mix(0.42, 1.15, smoothstep(0.10, 0.16, l)) * mix(0.55, 1., smoothstep(0., 0.5, in.uv.y));
        c *= 1. + 0.5 * d.p.x;
    } else if tipo == 6 {
        let p = in.uv;
        let longe = length((p - vec2(-1.3, 1.2)) / vec2(27., 24.));
        c *= 0.55 + 0.85 * fbm(p * 0.55) * (0.7 + 0.5 * ruido(p * 5.));
        c = mix(c, fundo, smoothstep(0.62, 1.12, longe));
    } else if tipo == 7 {
        return vec4(0., 0., 0., in.uv.x * in.uv.x * 0.62 * d.q.x);
    } else if tipo == 8 {
        // duas camadas de névoa passando uma por dentro da outra
        let p = in.uv;
        let n = fbm(p * 0.13 + vec2(t * 0.012, t * 0.004)) * 0.6 + fbm(p * 0.31 - vec2(t * 0.017, -t * 0.006) + 9.) * 0.4;
        let longe = length((p - vec2(-1.3, 1.2)) / vec2(25., 22.));
        a = smoothstep(0.40, 0.80, n) * mix(0.16, 0.62, smoothstep(0.35, 1.05, longe)) * d.q.x;
        return vec4(vec3(0.115, 0.150, 0.145), a);
    } else {
        // linhas: nunca mais finas que uma parte do pixel; o que falta de largura vira transparência
        let px = e * in.uv.y;
        let x = abs(in.uv.x) * in.uv.y;
        var l = 0.0045; var fino = 0.42; var cor = vec3(0.);
        var some = 1.;
        if tipo == 2 {
            // a região acende só o contorno de fora; o bairro, o dele
            let k = max(d.p.z, d.p.x * step(0.06, in.uv.y));
            l = mix(0.010, 0.022, k); fino = mix(0.75, 1.5, k); cor = mix(vec3(0.004, 0.006, 0.006), vec3(1.0, 0.72, 0.20), k);
        }
        if tipo == 3 { cor = mix(mix(c * 2.4 + 0.05, vec3(0.80, 0.72, 0.58), 0.45), vec3(0.10, 0.045, 0.004), d.p.z); some = 0.80; }
        if tipo == 4 { l = 0.012; fino = 0.7; cor = mix(vec3(0.055, 0.26, 0.50), vec3(0.16, 0.48, 0.74), smoothstep(0.72, 0.90, ruido(in.world_position.xz * 9. - vec2(t * 0.7, t * 0.4)))); }
        if tipo == 9 { l = 0.013; fino = 0.65; cor = mix(vec3(0.92, 0.82, 0.62), vec3(0.16, 0.07, 0.006), d.p.z); some = 0.92; }
        let w = max(l, fino * px);
        a = (1. - smoothstep(w - 0.5 * px, w + 0.5 * px, x)) * clamp(l / (fino * px), 0.25, 1.) * some * d.q.x;
        c = cor * (1. + 0.4 * d.p.x * f32(tipo != 2));
    }
    c = mix(c, fundo + c * 0.13, d.p.y);
    return vec4(c, a);
}
