// Cel shading do bairro. O alfa da cor do vértice diz o material (ver malha.rs).
#import bevy_pbr::{
    mesh_view_bindings as vista,
    prepass_utils,
    shadows,
    forward_io::VertexOutput,
}

struct Params { tam: vec2<f32>, translucido: f32, fora: f32 }
@group(#{MATERIAL_BIND_GROUP}) @binding(0) var<uniform> par: Params;
@group(#{MATERIAL_BIND_GROUP}) @binding(1) var campo: texture_2d<f32>;
@group(#{MATERIAL_BIND_GROUP}) @binding(2) var campo_s: sampler;
// luz dos postes (ver dia.rs): as oito lâmpadas mais próximas de cada quadrado de 4 m do bairro, duas em cada número, e a lista delas (lugar e vez de acender)
@group(#{MATERIAL_BIND_GROUP}) @binding(3) var quais: texture_2d<u32>;
@group(#{MATERIAL_BIND_GROUP}) @binding(4) var lampadas: texture_2d<f32>;

fn lin(r: f32, g: f32, b: f32) -> vec3<f32> { return pow(vec3(r, g, b), vec3(2.2)); }

fn h21(p: vec2<f32>) -> f32 {
    var q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
fn h22(p: vec2<f32>) -> vec2<f32> { return vec2(h21(p), h21(p + 57.31)); }
fn ruido(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(h21(i), h21(i + vec2(1., 0.)), u.x), mix(h21(i + vec2(0., 1.)), h21(i + vec2(1., 1.)), u.x), u.y);
}
fn fbm(p: vec2<f32>) -> f32 { return ruido(p) * 0.5 + ruido(p * 2.1 + 7.) * 0.3 + ruido(p * 4.3 + 3.) * 0.2; }

// distância até a divisa entre células de Voronoi: vira rachadura
fn racha(p: vec2<f32>) -> f32 {
    let n = floor(p); let f = fract(p);
    var mg = vec2(0.); var mr = vec2(0.); var md = 8.;
    for (var j = -1; j <= 1; j++) { for (var i = -1; i <= 1; i++) {
        let g = vec2(f32(i), f32(j)); let r = g + h22(n + g) - f; let d = dot(r, r);
        if d < md { md = d; mr = r; mg = g; }
    } }
    md = 8.;
    for (var j = -2; j <= 2; j++) { for (var i = -2; i <= 2; i++) {
        let g = mg + vec2(f32(i), f32(j)); let r = g + h22(n + g) - f; let d = r - mr;
        if dot(d, d) > 0.0001 { md = min(md, dot(0.5 * (mr + r), normalize(d))); }
    } }
    return md;
}
// remendo retangular por célula: x = distância da borda (negativa dentro), y = tom
fn remendo(p: vec2<f32>, cel: vec2<f32>, sal: f32, qtd: f32) -> vec2<f32> {
    let i = floor(p / cel); let f = (fract(p / cel) - 0.5) * cel;
    let a = h22(i + sal); let b = h22(i + sal + 19.7);
    if a.x > qtd { return vec2(9., 0.); }
    let meio = cel * (0.16 + 0.26 * b);
    let c = (cel * 0.5 - meio) * (a.yx * 2. - 1.) * 0.9;
    let q = f - c + (vec2(ruido(p * 1.7), ruido(p * 1.7 + 40.)) - 0.5) * 0.16;
    let d = abs(q) - meio;
    return vec2(max(d.x, d.y), h21(i + sal + 3.3));
}
fn traco(d: f32, larg: f32, px: f32) -> f32 { return (1. - smoothstep(larg, larg + max(px, 0.004), abs(d))) * clamp(larg * 2.5 / max(px, 0.0001), 0., 1.); }

fn asfalto(p0: vec2<f32>, via: f32, px: f32) -> vec3<f32> {
    let a = 0.119; // as ruas do bairro têm cerca de 7 graus de inclinação
    let p = vec2(p0.x * cos(a) + p0.y * sin(a), -p0.x * sin(a) + p0.y * cos(a));
    var c = lin(0.475, 0.455, 0.44);
    c *= 0.86 + 0.28 * smoothstep(0.35, 0.65, fbm(p * 0.16));
    c = mix(c, lin(0.55, 0.50, 0.45), smoothstep(0.5, 0.62, fbm(p * 0.45 + 11.)) * 0.5);
    // remendos em três camadas, uns sobre os outros
    var borda = 0.;
    let r1 = remendo(p, vec2(4.6, 6.8), 1., 0.6);
    let r2 = remendo(p + 2.3, vec2(3.1, 3.7), 5., 0.42);
    let r3 = remendo(p + 0.9, vec2(1.9, 2.3), 9., 0.24);
    for (var k = 0; k < 3; k++) {
        var r = r1; if k == 1 { r = r2; } if k == 2 { r = r3; }
        let tom = mix(vec3(0.42, 0.42, 0.47), vec3(1.45, 1.38, 1.28), step(0.55, r.y)) * (0.9 + 0.2 * fract(r.y * 7.));
        c = mix(c, lin(0.455, 0.44, 0.43) * tom, (1. - smoothstep(0., 0.03 + px, r.x)) * 0.85);
        borda = max(borda * step(0., r.x), traco(r.x, 0.013, px));
    }
    // rachaduras em rede, concentradas em algumas áreas
    let torto = p + (vec2(ruido(p * 2.2), ruido(p * 2.2 + 31.)) - 0.5) * 0.55;
    let zona = smoothstep(0.44, 0.60, fbm(p * 0.33 + 3.));
    let fina = traco(racha(torto * 1.15), 0.007, px * 1.15) * zona;
    let miuda = traco(racha(torto * 3.1 + 9.), 0.014, px * 3.1) * smoothstep(0.58, 0.68, fbm(p * 0.5 + 17.));
    let longa = traco(racha(torto * 0.27 + 5.), 0.0032, px * 0.27);
    c = mix(c, lin(0.16, 0.14, 0.14), clamp(max(max(fina, longa), max(miuda * 0.7, borda * 0.85)), 0., 1.) * 0.85);
    // buracos rasos com terra
    let bi = floor(p / 5.5); let b = h22(bi + 77.);
    if b.x < 0.34 {
        let q = p - (bi + 0.25 + 0.5 * h22(bi + 31.)) * 5.5;
        let raio = 0.22 + 0.5 * b.y;
        let d = length(q * vec2(1., 0.75)) - raio * (0.7 + 0.6 * ruido(p * 3.));
        let fundo = mix(lin(0.50, 0.36, 0.26), lin(0.38, 0.29, 0.24), step(0.5, ruido(p * 11.)));
        c = mix(c, fundo, 1. - smoothstep(0., 0.02 + px, d));
        c = mix(c, lin(0.13, 0.11, 0.11), traco(d, 0.03, px) * 0.9);
    }
    // terra vermelha e borda esfarelada junto ao meio-fio
    let e = -via + (fbm(p * 1.3) - 0.5) * 1.5;
    c = mix(c, lin(0.60, 0.41, 0.29), (1. - smoothstep(0.25, 0.33 + px, e)) * 0.85);
    c = mix(c, c * 0.72, traco(e - 0.32, 0.02, px));
    return c;
}
fn terra(p: vec2<f32>, via: f32) -> vec3<f32> {
    var c = mix(lin(0.66, 0.40, 0.26), lin(0.58, 0.34, 0.22), step(0.5, fbm(p * 0.6)));
    c = mix(c, lin(0.75, 0.52, 0.36), step(0.66, fbm(p * 1.9 + 4.)));
    c *= 1. - 0.2 * smoothstep(0.35, 0.2, abs(abs(via + 2.7) - 0.8)); // sulcos de pneu
    return mix(c, lin(0.70, 0.62, 0.52), step(0.93, ruido(p * 6.)));
}
fn grama(p: vec2<f32>) -> vec3<f32> {
    let c = mix(lin(0.47, 0.56, 0.27), lin(0.40, 0.49, 0.23), step(0.5, fbm(p * 0.9)));
    return mix(c, lin(0.62, 0.44, 0.30), step(0.60, fbm(p * 0.35 + 20.)));
}
fn calcada(p0: vec2<f32>, via: f32, px: f32) -> vec3<f32> {
    let a = 0.119;
    let p = vec2(p0.x * cos(a) + p0.y * sin(a), -p0.x * sin(a) + p0.y * cos(a));
    let q = h21(floor(p / 12.));
    var c = mix(lin(0.70, 0.66, 0.60), lin(0.60, 0.56, 0.51), step(0.5, h21(floor(p / 12.) + 4.)));
    c *= 0.92 + 0.16 * step(0.5, fbm(p * 0.8));
    let g = abs(fract(p / 1.5) - 0.5) * 1.5;
    let junta = max(traco(0.75 - g.x, 0.012, px), traco(0.75 - g.y, 0.012, px));
    let torto = p + (vec2(ruido(p * 2.), ruido(p * 2. + 31.)) - 0.5) * 0.5;
    let r = traco(racha(torto * 0.8), 0.006, px * 0.8) * step(0.5, fbm(p * 0.4 + 8.));
    if q > 0.72 && via > 0.95 && via < 1.35 { // piso tátil
        c = lin(0.68, 0.30, 0.23) * (0.85 + 0.15 * step(0.2, abs(fract(via * 8.) - 0.5)));
    }
    c = mix(c, lin(0.27, 0.24, 0.22), max(junta * 0.6, r * 0.8));
    // trechos de terra e mato nas frestas
    let mato = smoothstep(0.60, 0.62, fbm(p * 0.7 + 50.) + 0.10 * junta + select(0., 0.08, q < 0.25));
    return mix(c, mix(grama(p), lin(0.62, 0.44, 0.32), step(0.5, ruido(p * 1.5))), mato);
}
fn tijolos(uv: vec2<f32>, px: f32) -> vec3<f32> {
    let l = floor(uv.y / 0.13);
    let q = vec2(uv.x + 0.13 * (l % 2.), uv.y);
    let i = floor(q / vec2(0.26, 0.13));
    let f = (0.5 - abs(fract(q / vec2(0.26, 0.13)) - 0.5)) * vec2(0.26, 0.13);
    let c = mix(lin(0.76, 0.42, 0.28), lin(0.66, 0.34, 0.23), h21(i)) * (0.9 + 0.2 * h21(i + 9.));
    let j = 1. - smoothstep(0.007, 0.010 + px, min(f.x, f.y));
    return mix(c, lin(0.62, 0.54, 0.47), j * clamp(0.05 / max(px, 0.001), 0.35, 1.));
}
// cimento de pátio e de beco: placas grandes, manchas de óleo e mato nas juntas
fn patio(p: vec2<f32>, px: f32) -> vec3<f32> {
    var c = mix(lin(0.60, 0.575, 0.54), lin(0.52, 0.50, 0.475), step(0.5, h21(floor(p / 2.6))));
    c *= 0.92 + 0.16 * step(0.5, fbm(p * 0.6));
    c = mix(c, lin(0.33, 0.31, 0.30), smoothstep(0.66, 0.70, fbm(p * 0.45 + 31.)) * 0.55);
    let g = (0.5 - abs(fract(p / 2.6) - 0.5)) * 2.6;
    let junta = max(traco(g.x, 0.016, px), traco(g.y, 0.016, px));
    let r = traco(racha(p * 0.42 + (ruido(p * 1.8) - 0.5) * 0.25), 0.005, px * 0.42);
    c = mix(c, lin(0.25, 0.23, 0.21), max(junta * 0.7, r * 0.7));
    return mix(c, grama(p), smoothstep(0.62, 0.66, fbm(p * 0.8 + 70.) + 0.10 * junta));
}
// janelas de prédio. uv em metros, em módulos de 3 m; k diz o tipo de fachada
fn fachada(c0: vec3<f32>, uv: vec2<f32>, pw: vec2<f32>, px: f32, k: i32) -> vec3<f32> {
    let i = floor(uv / 3.);
    let f = uv - i * 3.;
    let sal = floor(c0.r * 61.) + floor(c0.b * 47.) * 3.;
    let h = h22(i + sal);
    let macio = max(px, 0.006);
    let vidro = lin(0.23, 0.31, 0.35);
    let reflexo = 1. - 0.75 * smoothstep(0.03, 0.12, px); // de longe as listras do vidro só fariam confusão
    var c = manchas(c0, vec2(uv.x, uv.y + 1.2), pw);
    // pingos de sujeira embaixo das janelas
    c = mix(c, c * 0.80, step(0.70, ruido(vec2(pw.x * 2.6, pw.y * 0.25))) * step(0.5, h.x) * 0.8);
    if k == 27 {
        // a coluna decide: janela larga ou a pequena do banheiro
        let peq = h21(vec2(i.x, sal)) > 0.74;
        let meia = select(vec2(0.80, 0.62), vec2(0.34, 0.34), peq);
        let q = vec2(f.x - 1.5, f.y - select(1.55, 1.85, peq));
        let e = abs(q) - meia;
        let d = max(e.x, e.y);
        var v = mix(vidro, lin(0.52, 0.66, 0.70), step(0.62, fract((uv.x + uv.y * 1.4) * 0.33 + h.y)) * 0.55 * reflexo);
        // persiana ou cortina até uma altura qualquer
        let desce = meia.y - 2. * meia.y * h.y * step(0.45, h.x);
        let ripa = 0.86 + 0.14 * step(0.35, fract(uv.y / 0.09)) * clamp(0.05 / macio, 0., 1.);
        v = mix(v, mix(lin(0.74, 0.70, 0.60), lin(0.60, 0.50, 0.42), step(0.80, h.x)) * ripa, step(desce, q.y) * step(0.45, h.x));
        v *= mix(1., 0.55, smoothstep(meia.y - 0.16, meia.y - 0.14, q.y)); // sombra do recuo
        v = mix(v, lin(0.72, 0.70, 0.65), traco(q.x, 0.022, px) * step(0.5, meia.x));
        c = mix(c, lin(0.80, 0.78, 0.72), 1. - smoothstep(0.08, 0.08 + macio, d));
        c = mix(c, c0 * 0.55, step(abs(q.x), meia.x + 0.14) * traco(q.y + meia.y + 0.15, 0.035, px)); // pingadeira
        c = mix(c, v, 1. - smoothstep(0., macio, d));
        c = mix(c, lin(0.10, 0.09, 0.10), max(traco(d, 0.012, px), traco(d - 0.08, 0.009, px) * 0.8));
    } else if k == 28 {
        // fita de vidro com montantes; o resto é parede
        let q = abs(f.y - 1.72) - 0.78;
        let m = abs(fract(uv.x / 1.5) - 0.5) * 1.5;
        let cel = h22(vec2(floor(uv.x / 1.5), i.y) + sal);
        var v = mix(vidro, lin(0.50, 0.64, 0.68), step(0.60, fract((uv.x + uv.y * 1.3) * 0.21 + cel.x * 0.4)) * 0.55 * reflexo * step(0.35, cel.y));
        v = mix(v, lin(0.68, 0.66, 0.58), step(2.5 - 1.56 * cel.y * step(0.6, cel.x), f.y) * step(0.6, cel.x));
        v *= mix(1., 0.55, smoothstep(2.32, 2.34, f.y));
        v = mix(v, lin(0.30, 0.31, 0.32), traco(0.75 - m, 0.032, px));
        c = mix(c, v, 1. - smoothstep(0., macio, q));
        c = mix(c, lin(0.10, 0.09, 0.10), traco(q, 0.016, px));
    } else {
        // vidro de cima a baixo, com a faixa da laje e um céu em faixas refletido
        let m = abs(fract(uv.x / 1.5) - 0.5) * 1.5;
        let cel = h21(vec2(floor(uv.x / 1.5), i.y) + sal);
        let ceu = fbm(vec2(pw.x * 0.05, pw.y * 0.075) + 3.);
        var v = mix(c0 * 0.62, c0 * 1.25 + 0.05, step(0.5, ceu + (cel - 0.5) * 0.10));
        v = mix(v, c0 * 1.7 + 0.16, step(0.60, ceu + (cel - 0.5) * 0.10));
        v = mix(v, c0 * 0.42, step(f.y, 0.62));
        c = mix(v, lin(0.16, 0.17, 0.19), max(traco(0.75 - m, 0.026, px), max(traco(f.y - 0.62, 0.02, px), traco(min(f.y, 3. - f.y), 0.02, px))));
    }
    // linha da laje entre os andares
    if k != 29 { c = mix(c, c0 * 0.50, traco(min(f.y, 3. - f.y), 0.020, px) * 0.8); }
    return c;
}
fn manchas(c0: vec3<f32>, uv: vec2<f32>, p: vec2<f32>) -> vec3<f32> {
    let n = fbm(p * vec2(0.9, 1.4));
    var c = c0 * (0.94 + 0.12 * step(0.52, n));
    c = mix(c, c * lin(0.80, 0.72, 0.64), 1. - smoothstep(0.25, 0.30, uv.y - n * 0.7)); // umidade embaixo
    let esc = ruido(vec2(p.x * 3.5, p.y * 0.35));
    return mix(c, c * 0.80, step(0.74, esc) * step(1.0, uv.y)); // escorridos
}
// chão da mata: terra escura, folhas secas e musgo
fn serrapilheira(p: vec2<f32>) -> vec3<f32> {
    var c = mix(lin(0.36, 0.29, 0.19), lin(0.29, 0.25, 0.16), step(0.5, fbm(p * 0.8)));
    c = mix(c, lin(0.52, 0.38, 0.22), step(0.64, ruido(p * 5.)));
    return mix(c, lin(0.30, 0.38, 0.17), step(0.56, fbm(p * 0.5 + 7.)));
}
// arenito: camadas deitadas, lascas e musgo no alto
fn rocha(c0: vec3<f32>, p: vec3<f32>, n: vec3<f32>, px: f32) -> vec3<f32> {
    let q = vec2(p.x + p.z, p.y);
    let y = p.y + (fbm(vec2(p.x + p.z, p.x - p.z) * 0.22) - 0.5) * 1.5;
    let i = floor(y / 0.62);
    var c = c0 * (0.80 + 0.36 * h21(vec2(i, 3.)));
    c = mix(c, c0 * vec3(1.16, 1.04, 0.86), step(0.62, fbm(q * vec2(0.8, 2.2))) * 0.6);
    let f = abs(fract(y / 0.62) - 0.5) * 0.62;
    let junta = traco(0.31 - f, 0.018, px) * step(0.40, ruido(q * 0.9 + i * 3.7));
    let r = traco(racha(q * vec2(0.42, 0.62) + (ruido(q * 1.4) - 0.5) * 0.4), 0.013, px * 0.6);
    c = mix(c, c0 * 0.28, clamp(max(junta, r) * 0.85, 0., 1.));
    let musgo = smoothstep(0.55, 0.62, n.y + (fbm(p.xz * 0.9) - 0.5) * 0.5);
    return mix(c, mix(lin(0.42, 0.52, 0.24), lin(0.34, 0.44, 0.20), step(0.5, fbm(p.xz * 1.1))), musgo);
}
// serra ao longe, em volta de tudo
fn serra(az: f32, k: f32) -> f32 {
    let d = vec2(cos(az), sin(az)) * k;
    return (fbm(d * 2.3 + 40.) - 0.30) * 0.13 + (ruido(d * 9.) - 0.5) * 0.010;
}
// A hora do dia, pela altura do sol (o seno): quanto já é noite, quanto é pôr ou nascer do sol e quanto a tarde esquentou.
// No meio da manhã, que é quando a partida começa, os três valem zero e tudo sai com as cores de sempre.
struct Hora { noite: f32, ocaso: f32, tarde: f32 }
fn hora(y: f32) -> Hora {
    return Hora(1. - smoothstep(-0.16, 0., y), smoothstep(-0.18, -0.02, y) * (1. - smoothstep(0.02, 0.28, y)), 1. - smoothstep(0.14, 0.50, y));
}
// poeira na distância: a cor do horizonte
fn poeira(h: Hora) -> vec3<f32> {
    var c = mix(lin(0.97, 0.84, 0.66), lin(0.99, 0.79, 0.54), h.tarde);
    c = mix(c, lin(0.93, 0.60, 0.44), h.ocaso);
    return mix(c, lin(0.10, 0.135, 0.25), h.noite);
}
// lâmpada cuja vez chegou há `desde` (na conta dos postes, de 0 a 1): nos primeiros instantes ela falha, como lâmpada de rua esquentando
fn acesa(desde: f32) -> f32 { return step(0., desde) * max(step(0.07, desde), step(0.42, fract(desde * 64.))); }
// luz dos postes num ponto: as lâmpadas que o alcançam, cada uma com o seu cone para baixo. Vale 1 no chão embaixo de uma
fn postes(p: vec3<f32>, n: vec3<f32>, acesos: f32) -> f32 {
    let cel = clamp(vec2<i32>(floor((p.xz + par.tam * 0.5) / 4.)), vec2<i32>(0, 0), vec2<i32>(textureDimensions(quais)) - 1);
    let q = textureLoad(quais, cel, 0);
    var soma = 0.;
    for (var i = 0u; i < 8u; i++) {
        let qual = (q[i / 2u] >> (16u * (i % 2u))) & 65535u;
        if qual == 65535u { break; } // vêm da mais próxima para a mais distante: acabou
        let l = textureLoad(lampadas, vec2<i32>(i32(qual % 256u), i32(qual / 256u)), 0);
        let v = l.xyz - p;
        let r = max(length(v), 0.01);
        let alcance = clamp(1. - r * r / (17. * 17.), 0., 1.);
        soma += alcance * alcance * smoothstep(0.05, 0.35, v.y / r) * smoothstep(-0.05, 0.25, dot(n, v) / r) * acesa(acesos - l.w);
    }
    return soma * 1.65;
}
// `sol`: onde ele está, mesmo abaixo do chão; `lua`: de onde vem a luz, que de noite é a dela
fn nuvens(d: vec3<f32>, sol: vec3<f32>, lua: vec3<f32>, h: Hora) -> vec3<f32> {
    let y = max(d.y, 0.);
    // 1 olhando para o lado do sol, 0 para o lado oposto: no pôr do sol um lado pega fogo e o outro fica lilás
    let lado = dot(normalize(d.xz + vec2(0.00001, 0.)), normalize(sol.xz + vec2(0.00001, 0.))) * 0.5 + 0.5;
    var baixo = mix(lin(0.99, 0.86, 0.66), lin(1.0, 0.80, 0.50), h.tarde * 0.8);
    var alto = mix(lin(0.52, 0.74, 0.86), lin(0.44, 0.63, 0.86), h.tarde * 0.8);
    baixo = mix(baixo, mix(lin(0.78, 0.56, 0.64), lin(1.0, 0.55, 0.20), lado * lado), h.ocaso);
    alto = mix(alto, lin(0.31, 0.38, 0.66), h.ocaso);
    baixo = mix(baixo, lin(0.13, 0.17, 0.30), h.noite);
    alto = mix(alto, lin(0.045, 0.065, 0.16), h.noite);
    var c = mix(baixo, alto, smoothstep(0.0, 0.42, y));
    let q = d.xz / (y + 0.16) * vec2(0.9, 1.5);
    let n = fbm(q * 1.3 + 4.);
    let m = smoothstep(0.03, 0.12, y);
    // estrelas: uma em cada quadradinho de uma grade no espaço, onde ela corta o céu; as nuvens tapam
    if h.noite > 0. {
        let g = d * 46.;
        let gi = floor(g);
        let s1 = h22(gi.xz + gi.y * 17.3);
        let s2 = h22(gi.xy + gi.z * 7.7 + 5.1);
        let longe = length(g - gi - 0.5 - (vec3(s1.x, s2.x, s1.y) - 0.5) * 0.7);
        let pisca = 0.72 + 0.28 * sin(vista::globals.time * (1.2 + 3. * s1.y) + s2.x * 40.);
        let estrela = (1. - smoothstep(0.02 + 0.03 * s2.y, 0.045 + 0.05 * s2.y, longe)) * (0.3 + 0.7 * s2.y * s2.y) * pisca;
        c += mix(vec3(0.78, 0.86, 1.), vec3(1., 0.92, 0.78), s1.x) * estrela * h.noite * smoothstep(0.03, 0.25, y) * (1. - step(0.60, n) * m);
        // a lua: só aparece com a noite fechada, quando a luz que chega já é a dela
        let aparece = smoothstep(0.25, 0.75, h.noite);
        let dl = distance(d, lua);
        let halo = 1. - smoothstep(0.045, 0.34, dl);
        c += lin(0.50, 0.60, 0.85) * halo * halo * 0.22 * aparece;
        let l1 = normalize(cross(lua, vec3(0., 1., 0.)));
        let mares = 1. - 0.13 * step(0.55, fbm(vec2(dot(d - lua, l1), dot(d - lua, cross(lua, l1))) * 34. + 7.));
        c = mix(c, lin(0.94, 0.93, 0.84) * mares, (1. - smoothstep(0.0445, 0.0475, dl)) * aparece);
    }
    // o sol: disco e clarão, que crescem e ficam vermelhos perto do horizonte
    if h.noite < 1. {
        let rente = 1. - smoothstep(0.02, 0.34, sol.y);
        let ds = distance(d, sol);
        let cor_sol = mix(lin(1., 0.97, 0.86), lin(1., 0.48, 0.14), rente);
        let fogo = 1. - smoothstep(0., mix(0.30, 0.75, rente), ds);
        c += cor_sol * fogo * fogo * mix(0.10, 0.55, rente) * (1. - h.noite);
        let raio = mix(0.036, 0.060, rente);
        c = mix(c, cor_sol, 0.30 * (1. - smoothstep(raio * 1.55 - 0.0015, raio * 1.55 + 0.0015, ds)) * (1. - h.noite));
        c = mix(c, cor_sol, (1. - smoothstep(raio - 0.0015, raio + 0.0015, ds)) * (1. - h.noite));
    }
    // nuvens: douradas e rosadas no pôr do sol, cinza-azuladas de noite
    var n1 = mix(lin(1., 0.90, 0.78), mix(lin(0.62, 0.46, 0.60), lin(1.0, 0.58, 0.36), lado), h.ocaso);
    var n2 = mix(lin(1., 0.97, 0.90), mix(lin(0.80, 0.60, 0.68), lin(1.0, 0.80, 0.52), lado), h.ocaso);
    n1 = mix(n1, lin(0.15, 0.19, 0.31), h.noite);
    n2 = mix(n2, lin(0.21, 0.26, 0.39), h.noite);
    c = mix(c, n1, step(0.60, n) * m * 0.85);
    c = mix(c, n2, step(0.645, n) * m * 0.9);
    let az = atan2(d.z, d.x);
    let hz = d.y / max(length(d.xz), 0.001);
    let e = 0.0011; // um pixel, mais ou menos: derivada aqui o navegador não aceita
    // a serra: contra a luz no pôr do sol, um vulto escuro de noite
    var s_longe = mix(lin(0.80, 0.76, 0.66), mix(lin(0.52, 0.42, 0.52), lin(0.62, 0.36, 0.26), lado), h.ocaso);
    var s_perto = mix(lin(0.70, 0.71, 0.60), mix(lin(0.42, 0.34, 0.44), lin(0.46, 0.26, 0.22), lado), h.ocaso);
    s_longe = mix(s_longe, lin(0.085, 0.11, 0.20), h.noite);
    s_perto = mix(s_perto, lin(0.06, 0.08, 0.15), h.noite);
    c = mix(c, s_longe, 1. - smoothstep(-e, e, hz - 0.022 - serra(az, 2.1)));
    return mix(c, s_perto, 1. - smoothstep(-e, e, hz - 0.004 - serra(az, 3.7)));
}

@fragment
fn fragment(in: VertexOutput) -> @location(0) vec4<f32> {
    let k = i32(round(in.color.a * 32.));
    let p = in.world_position.xyz;
    // o navegador só aceita derivadas fora de qualquer desvio
    let pc = length(fwidth(in.world_position.xz));
    let px = fwidth(in.uv.x) + fwidth(in.uv.y);
    let pw_px = pc + fwidth(in.world_position.y);
    // para onde a face está virada de verdade, pela inclinação dela na tela: diz o que é topo de meio-fio, mais abaixo
    let face = cross(dpdx(in.world_position.xyz), dpdy(in.world_position.xyz));
    let olho = vista::view.world_position.xyz;
    let dist = distance(p, olho);
    let uv = in.uv;
    // a hora do dia chega com a luz (ver dia.rs): de onde ela vem, a cor dela e, no quarto número, a força;
    // na luz ambiente, que este shader não usa, vêm onde está o sol e quanto os postes já acenderam
    let astro = vista::lights.directional_lights[0].direction_to_light.xyz;
    let cor_luz = vista::lights.directional_lights[0].color;
    let ceu = vista::lights.ambient_color;
    let hr = hora(ceu.y);
    if k == 18 { return vec4(nuvens(normalize(p - olho), ceu.xyz, astro, hr), 1.); }
    let nor = normalize(in.world_normal);
    var c = in.color.rgb;
    var alfa = 1.;
    var faixa_extra = 0.;
    // plano "de parede" para o ruído
    let pw = vec2(p.x + p.z, p.y);

    if k == 1 {
        let t = textureSampleLevel(campo, campo_s, p.xz / par.tam + 0.5, 0.);
        let via = (t.r - 0.5) * 32.;
        if (t.a - 0.5) * 32. + 0.6 + (fbm(p.xz * 0.55) - 0.5) * 4. > 0. { c = serrapilheira(p.xz); }
        else if via < 0. {
            if t.b > 0.5 { c = terra(p.xz, via); } else { c = asfalto(p.xz, via, pc); }
        } else if t.g > 0.5 {
            // o vértice preto marca terreno sem casa; o ruído desfaz a borda reta
            if in.color.r - in.color.b > 0.5 { c = patio(p.xz, pc); } else {
            let solto = 1. - in.color.r + (fbm(p.xz * 0.9) - 0.5) * 0.5;
            if solto > 0.5 {
                c = mix(lin(0.42, 0.50, 0.23), lin(0.34, 0.43, 0.20), step(0.5, fbm(p.xz * 0.9)));
                c = mix(c, lin(0.56, 0.56, 0.28), step(0.62, fbm(p.xz * 1.7 + 9.)));
                c = mix(c, mix(lin(0.62, 0.42, 0.29), lin(0.54, 0.36, 0.25), step(0.5, ruido(p.xz * 2.5))), step(0.62, fbm(p.xz * 0.30 + 20.)));
            } else { c = mix(grama(p.xz), lin(0.60, 0.56, 0.50), step(0.5, fbm(p.xz * 0.12))); }
            }
        } else if (via < 4.5 && t.b < 0.5) || in.color.r - in.color.g > 0.5 { c = calcada(p.xz, via, pc); } else { c = grama(p.xz); }
    } else if k == 2 || k == 5 { c = manchas(c, uv, pw); }
    else if k == 3 {
        let n = fbm(pw * vec2(0.55, 0.8) + 13.) + 0.10 * (1. - smoothstep(0., 1.6, uv.y));
        c = manchas(c, uv, pw);
        c = mix(c, lin(0.74, 0.70, 0.63), smoothstep(0.575, 0.58, n));
        c = mix(c, tijolos(uv, px), smoothstep(0.605, 0.61, n));
        c = mix(c, lin(0.25, 0.18, 0.15), smoothstep(0.600, 0.605, n) * (1. - smoothstep(0.612, 0.617, n)));
    } else if k == 4 { c = manchas(tijolos(uv, px), uv, pw); }
    else if k == 6 || k == 8 {
        let u = select(uv.x / 0.16, uv.y / 0.11, k == 8);
        let s = fract(u);
        c = mix(c, c * mix(0.62, 1., smoothstep(0.0, 0.10, s) * (1. - smoothstep(0.55, 0.60, s)) * 0.6 + 0.4), clamp(0.08 / max(px, 0.001), 0., 1.));
        let f = fbm(pw * 1.6 + 5.) - uv.y * 0.35;
        c = mix(c, lin(0.50, 0.28, 0.17), smoothstep(0.42, 0.45, f) * 0.85);
    } else if k == 7 {
        let b = abs(fract(uv.x / 0.13) - 0.5);
        let h = abs(fract(uv.y / 1.05 + 0.08) - 0.5);
        c = mix(lin(0.17, 0.17, 0.19), c, max(step(0.32, b), step(0.46, h)));
    } else if k == 9 {
        let s = fract(uv.x / 0.24); let l = fract(uv.y / 0.38);
        let i = floor(vec2(uv.x / 0.24, uv.y / 0.38));
        let det = clamp(0.10 / max(px, 0.001), 0., 1.);
        c *= mix(1., (0.85 + 0.3 * h21(i)) * mix(0.55, 1., smoothstep(0.08, 0.2, s)) * mix(0.62, 1., smoothstep(0.04, 0.14, l)), det);
        c = mix(c, c * 0.65, step(0.6, fbm(uv * 0.7)));
    } else if k == 10 {
        let n = ruido(vec2(p.x + p.z * 0.7, p.y + p.z * 0.4) * 3.2);
        faixa_extra = (n - 0.5) * 0.9;
        c = mix(c, c * vec3(1.25, 1.2, 0.95), step(0.66, n));
    } else if k == 25 {
        c = mix(c * 0.62, c * 1.12, smoothstep(0.05, 0.75, uv.y)); // capim escuro no pé, claro na ponta
    } else if k == 26 { c = rocha(c, p, nor, pw_px); }
    else if k >= 27 && k <= 29 { c = fachada(c, uv, pw, px, k); }
    else if k == 11 {
        let o = fbm(p.xz * 0.8 + vista::globals.time * 0.15);
        c = mix(c, lin(0.80, 0.92, 0.92), step(0.62, o));
    } else if k == 12 {
        let n = fbm(p.xz * 0.7);
        c = mix(c, lin(0.90, 0.88, 0.83), step(0.5, n) * 0.8);
        let j = abs(fract((p.x + p.z) / 1.) - 0.5);
        c = mix(c, c * 0.45, step(0.48, j));
    } else if k == 13 || k == 31 {
        c = mix(c, lin(0.62, 0.76, 0.80), step(0.5, fract((p.x + p.z + p.y * 1.4) * 0.45)) * 0.45);
    } else if k == 14 { c *= 0.80 + 0.2 * smoothstep(0.2, 0.5, abs(fract(uv.x / 0.18) - 0.5)); }
    else if k == 16 {
        // concertina: argolas sobrepostas
        var a = 0.;
        for (var i = -2; i <= 2; i++) {
            let cx = (floor(uv.x / 0.2) + f32(i) + 0.5) * 0.2;
            let d = length(vec2(uv.x - cx, (uv.y - 0.5) * 0.6)) - 0.27;
            a = max(a, 1. - smoothstep(0.005, 0.008 + px * 0.6, abs(d)));
        }
        let f = max(a, 1. - smoothstep(0.006, 0.02, abs(uv.y - 0.5)));
        alfa = f * clamp(0.09 / max(px, 0.001), 0.25, 1.);
    } else if k == 17 {
        // cerca elétrica: hastes e cinco fios
        let v = uv.y * 0.75;
        let h = 1. - smoothstep(0.014, 0.018 + px * 0.5, abs(fract(uv.x / 2.4) - 0.5) * 2.4);
        let f = 1. - smoothstep(0.004, 0.007 + px * 0.5, abs(fract(v / 0.145) - 0.5) * 0.145);
        alfa = max(h, f * 0.8) * clamp(0.12 / max(px, 0.001), 0.25, 1.);
    }
    // ---------- personagem e objetos de perto ----------
    var risco = 0.; var brilho = 0.;
    let ver = normalize(olho - p);
    if k == 19 { // tecido: dobras irregulares na sombra e riscos de tinta
        let n = fbm(uv * vec2(9., 6.)); let n2 = fbm(uv * vec2(15., 21.) + 7.);
        faixa_extra = (n - 0.5) * 1.05;
        c *= 0.93 + 0.14 * step(0.52, n2);
        risco = (1. - smoothstep(0.004, 0.012, abs(n - 0.5))) * step(0.56, n2) * 0.55;
    } else if k == 20 { faixa_extra = 0.10; }
    else if k == 21 { // cabelo raspado: pontinhos
        let n = ruido(vec2(uv.x * 900., uv.y * 520.));
        c *= 0.72 + 0.56 * n;
        faixa_extra = -0.10;
    } else if k == 22 { // couro e lona: manchas e arranhões
        let n = fbm(uv * vec2(11., 8.) + 3.);
        faixa_extra = (n - 0.5) * 0.85;
        c *= mix(0.86, 1.12, step(0.5, fbm(uv * vec2(6., 5.) + 21.)));
        risco = (1. - smoothstep(0.003, 0.010, abs(n - 0.46))) * step(0.55, ruido(uv * 22.)) * 0.45;
    } else if k == 23 { // metal: reflexo duro
        let h = normalize(ver + vista::lights.directional_lights[0].direction_to_light.xyz);
        brilho = smoothstep(0.80, 0.84, dot(nor, h)) * 0.13 + smoothstep(0.35, 0.40, nor.y) * 0.05;
    } else if k == 24 { return vec4(c, 1. - par.fora); }
    else if k == 30 && uv.y > 2. { // fumaça do sinalizador: clara do lado do sol, rala na beirada, com manchas que passam
        let meio = max(dot(nor, ver), 0.);
        let n = ruido(vec2(p.x + p.z * 0.6, p.y * 0.9 - vista::globals.time * 1.1) * 1.3);
        let claro = smoothstep(-0.10, 0.10, dot(nor, astro) + (n - 0.5) * 0.9);
        return vec4(c * mix(0.66, 1.08, claro), smoothstep(0.02, 0.62, meio + (n - 0.5) * 0.35) * 0.50);
    }
    else if k == 30 { // lente e clarão de poste: uv.x é a vez de acender e uv.y diz qual dos dois
        let meio = max(dot(nor, ver), 0.); // 1 no meio da bola do clarão, 0 na beirada
        let cl = mix(lin(1., 0.95, 0.76), mix(lin(1., 0.58, 0.18), lin(1., 0.90, 0.60), meio * meio * meio), uv.y);
        return vec4(cl, mix(1., meio * meio * meio * 0.9, uv.y) * acesa(ceu.w - uv.x));
    }
    if alfa < 0.02 || (par.fora > 0. && dot(nor, ver) < 0.) { discard; }

    // ---------- luz em faixas ----------
    let sol = astro;
    let vz = dot(vec4(vista::view.view_from_world[0].z, vista::view.view_from_world[1].z, vista::view.view_from_world[2].z, vista::view.view_from_world[3].z), vec4(p, 1.));
    let ndl = dot(nor, sol);
    // o meio-fio é baixo demais para o mapa de sombras: de longe a face dele pegava a própria sombra aos pedaços, e com o sol andando os pedaços
    // mudavam de lugar a cada quadro. O topo recebe a sombra de quem está um palmo acima, e as laterais ficam na sombra, como sempre apareceram
    let baixo = k == 12;
    let som = shadows::fetch_directional_shadow(0u, select(in.world_position, in.world_position + vec4(0., 0.3, 0., 0.), baixo), select(nor, vec3(0., 1., 0.), baixo), vz);
    var luz = smoothstep(0.02, 0.06, ndl + faixa_extra * 0.5) * smoothstep(0.35, 0.6, som);
    if k == 1 { luz = smoothstep(0.35, 0.6, som); }
    if baixo { luz = step(0.25 * dot(face, face), face.y * face.y) * smoothstep(0.35, 0.6, som); }
    if k == 15 { luz = 0.5; }
    luz *= cor_luz.a; // some quando o sol encosta no horizonte e volta com a lua
    let forte = luz * smoothstep(0.62, 0.66, ndl + faixa_extra * 0.35);
    // a sombra é a luz do céu: azul de dia, lilás no pôr do sol, azul-escura de noite
    let do_ceu = mix(mix(vec3(1.), vec3(1.12, 0.86, 0.92), hr.ocaso), vec3(0.36, 0.48, 0.64), hr.noite);
    let sombra = mix(vec3(0.27, 0.27, 0.42), vec3(0.36, 0.38, 0.54), smoothstep(-0.1, 0.1, nor.y)) * do_ceu;
    let cor_base = c;
    // luz dos postes, em faixas como a do sol; com o céu ainda claro ela mal aparece
    var clarao = vec3(0.);
    if ceu.w > 0. {
        let s = postes(p, nor, ceu.w);
        clarao = vec3(0.80, 0.54, 0.26) * (0.20 * smoothstep(0.035, 0.055, s) + 0.30 * smoothstep(0.22, 0.25, s) + 0.50 * smoothstep(0.58, 0.62, s)) * mix(0.35, 1., hr.noite);
    }
    // a luz de agora perto da de sempre, a do meio da manhã
    let rel = cor_luz.rgb / vec3(1.0, 0.86, 0.66);
    c *= mix(sombra, cor_luz.rgb, luz) + forte * vec3(0.14, 0.13, 0.08) * rel + clarao;
    if k >= 19 && k < 26 {
        c *= 1.12;
        c += cor_base * vec3(0.10, 0.06, 0.05) * (1. - luz) * f32(k == 20) * (1. - 0.6 * hr.noite); // pele não fica azul na sombra
        // luz de recorte: separa o personagem do fundo
        let recorte = smoothstep(0.60, 0.68, 1. - max(dot(nor, ver), 0.)) * smoothstep(-0.25, 0.15, dot(nor, sol));
        let frio = mix(vec3(1.), vec3(0.42, 0.52, 0.80), hr.noite); // de noite o recorte e o brilho são do luar
        c += (cor_base * 0.55 + vec3(0.05, 0.04, 0.03)) * recorte * (0.35 + 0.65 * luz) * frio;
        c += vec3(1., 0.93, 0.80) * brilho * (0.3 + 0.7 * luz) * frio;
        c = mix(c, vec3(0.010, 0.009, 0.013), risco);
    }
    // janela de casa com a luz acesa: acende junto com os postes, cada uma na sua vez
    if k == 31 && ceu.w > 0. {
        let vez = 0.1 + 0.8 * h21(floor(p.xz / 3.) + floor(p.y / 3.) * 7.);
        let dentro = mix(lin(1., 0.72, 0.36), lin(1., 0.87, 0.56), step(0.5, fract((p.x + p.z + p.y * 1.4) * 0.45)));
        c = mix(c, dentro, step(vez, ceu.w));
    }

    // ---------- contorno preto ----------
#ifdef DEPTH_PREPASS
#ifdef NORMAL_PREPASS
    if par.translucido < 0.5 && k != 15 {
        // nas fotos do estúdio (telas pequenas) o traço é mais grosso, porque elas são reduzidas
        let e = select(max(1., vista::view.viewport.w / 900.), 2., vista::view.viewport.w < 400.);
        let f = in.position;
        let lim = vista::view.viewport.xy + vista::view.viewport.zw - 1.;
        let q = array(vec4(min(f.x + e, lim.x), f.yzw), vec4(max(f.x - e, 0.), f.yzw), vec4(f.x, min(f.y + e, lim.y), f.zw), vec4(f.x, max(f.y - e, 0.), f.zw));
        var z = array<f32, 4>(); var dn = 0.;
        let n0 = prepass_utils::prepass_normal(f, 0u);
        for (var i = 0; i < 4; i++) {
            z[i] = prepass_utils::prepass_depth(q[i], 0u);
            dn = max(dn, 1. - dot(n0, prepass_utils::prepass_normal(q[i], 0u)));
        }
        let z0 = f.z;
        // num plano, a profundidade varia em linha reta na tela: só quinas passam
        let lap = max(abs(z[0] + z[1] - 2. * z0), abs(z[2] + z[3] - 2. * z0)) / z0;
        let some = 1. - smoothstep(45., 130., dist);
        let l = max(smoothstep(0.03, 0.07, lap), smoothstep(0.25, 0.45, dn) * select(1., 0.55, k == 10) * select(1., 0.80, k >= 19 && k != 31) * select(1., 0.75, k == 26)); // 31 é vidro de janela: de dia igual ao 13
        // folha fina de capim: traço verde-escuro, senão vira só risco preto
        c = mix(c, select(vec3(0.012, 0.010, 0.016), c * 0.35, k == 25), l * (0.25 + 0.7 * some) * select(1., 0.6, k == 25));
    }
#endif
#endif
    // poeira na distância, da cor do horizonte daquela hora
    let v = 1. - exp(-pow(dist / 330., 1.6));
    c = mix(c, poeira(hr), clamp(v, 0., 1.));
    return vec4(c, alfa * (1. - par.fora)); // `fora`: quanto some o zumbi que entra na frente da câmera
}
