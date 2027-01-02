// Mapa do canto (redondo) e mapa grande da tecla M (retangular).
#import bevy_render::globals::Globals
#import bevy_ui::ui_vertex_output::UiVertexOutput
struct Dados { centro: vec2<f32>, giro: f32, raio: f32, tam: vec2<f32>, eu: vec2<f32>, olhar: f32, forma: f32, furtivo: vec2<f32>, ondas: array<vec4<f32>, 3>, marcas: array<vec4<f32>, 3>,
    olhos: array<vec4<f32>, 3>, zumbis: array<vec4<f32>, 12>, alcances: array<vec4<f32>, 3>, forcas: array<vec4<f32>, 3>, vistos: array<vec4<u32>, 96> }
@group(0) @binding(1) var<uniform> globais: Globals;
@group(1) @binding(0) var<uniform> d: Dados;
@group(1) @binding(1) var campo: texture_2d<f32>;
@group(1) @binding(2) var campo_s: sampler;
@group(1) @binding(3) var planta: texture_2d<f32>;

fn gira(v: vec2<f32>, a: f32) -> vec2<f32> { let c = cos(a); let s = sin(a); return vec2(v.x * c - v.y * s, v.x * s + v.y * c); }
fn h21(p: vec2<f32>) -> f32 { var q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
fn ruido(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f * f * (3. - 2. * f);
    return mix(mix(h21(i), h21(i + vec2(1., 0.)), u.x), mix(h21(i + vec2(0., 1.)), h21(i + vec2(1., 1.)), u.x), u.y);
}
fn cobre(c: vec3<f32>, n: vec3<f32>, dist: f32, e: f32) -> vec3<f32> { return mix(c, n, 1. - smoothstep(0., e, dist)); }
// de onde o zumbi `z` vê quem está agachado: 64 direções em volta dele, cada uma com 16 faixas de distância, um bit por faixa
fn visto(z: u32, raio: u32, faixa: u32) -> f32 { return f32((d.vistos[z * 8u + raio / 8u][(raio / 2u) % 4u] >> ((raio % 2u) * 16u + faixa)) & 1u); }

@fragment
fn fragment(in: UiVertexOutput) -> @location(0) vec4<f32> {
    let grande = d.forma > 0.;
    let asp = select(1., d.forma, grande);
    let q = (in.uv * 2. - 1.) * vec2(asp, 1.);
    let r = length(q);
    let e = fwidth(q.y) * 1.3;
    let m = d.raio;                    // metros na meia altura
    let w = d.centro + gira(q, -d.giro) * m;
    let px = e * m;                    // metros por pixel
    let uv = w / d.tam + 0.5;
    let t = textureSampleLevel(campo, campo_s, uv, 0.);
    // casas e lotes com quatro leituras, para não serrilhar de longe
    let k = vec2(px * 0.35) / d.tam;
    var pl = vec2(0.); var lote = 0.;
    for (var i = 0; i < 4; i++) {
        let o = uv + k * vec2(f32(i % 2) * 2. - 1., f32(i / 2) * 2. - 1.);
        pl += textureSampleLevel(planta, campo_s, o, 0.).rg * 0.25;
        lote += textureSampleLevel(campo, campo_s, o, 0.).g * 0.25;
    }
    let via = (t.r - 0.5) * 32.;

    // terreno, quadras, casas, água e ruas
    var cor = mix(vec3(0.030, 0.052, 0.050), vec3(0.036, 0.060, 0.050), step(0.5, ruido(w * 0.05)));
    cor = mix(cor, vec3(0.046, 0.068, 0.072), smoothstep(0.3, 0.7, lote));
    let traco = smoothstep(0.08, 0.40, lote) * (1. - smoothstep(0.60, 0.92, lote));
    cor = mix(cor, vec3(0.13, 0.20, 0.205), traco * clamp(1.1 - px * 0.7, 0.15, 0.8));
    cor = mix(cor, vec3(0.115, 0.155, 0.160), smoothstep(0.35, 0.65, pl.x));
    cor = mix(cor, vec3(0.20, 0.27, 0.27), smoothstep(0.1, 0.45, pl.x) * (1. - smoothstep(0.55, 0.9, pl.x)) * clamp(1.1 - px, 0., 0.8));
    cor = mix(cor, vec3(0.06, 0.24, 0.38), smoothstep(0.25, 0.6, pl.y));
    let pista = mix(vec3(0.40, 0.46, 0.45), vec3(0.42, 0.21, 0.095), step(0.5, t.b));
    cor = mix(cor, vec3(0.012, 0.018, 0.020), 1. - smoothstep(0.4 + px * 1.2, 0.4 + px * 2.6, via));
    // no esgoto, o que ele já andou fica pintado
    let andou = smoothstep(0.42, 0.58, textureSampleLevel(planta, campo_s, uv, 0.).b);
    let chao = mix(pista, vec3(0.10, 0.56, 0.66), andou);
    cor = mix(cor, chao, 1. - smoothstep(-px * 0.6, px * 0.6, via - 0.1));
    // mata em volta: tapa tudo que fica do lado de fora, com copas miúdas e uma beira clara
    let borda = max(abs(w.x / d.tam.x), abs(w.y / d.tam.y));
    let mata = max((t.a - 0.5) * 32., (borda - 0.5) * 4000.);
    let copa = ruido(w * 0.16) * 0.6 + ruido(w * 0.37 + 9.) * 0.4;
    let verde = mix(vec3(0.010, 0.036, 0.022), vec3(0.022, 0.082, 0.042), smoothstep(0.35, 0.65, copa));
    cor = mix(cor, verde, smoothstep(-px * 0.7, px * 0.7, mata));
    cor = mix(cor, vec3(0.10, 0.24, 0.12), 1. - smoothstep(0.3 + px * 0.8, 0.9 + px * 1.8, abs(mata)));
    // malha de 100 m
    let g = abs(fract(w / 100. + 0.5) - 0.5) * 100.;
    cor = mix(cor, vec3(0.30, 0.38, 0.38), (1. - smoothstep(px * 0.5, px * 1.4, min(g.x, g.y))) * select(0.10, 0.16, grande));
    // agachado, o mapa do canto escurece
    let furtivo = select(clamp(d.furtivo.x, 0., 1.), 0., grande);
    cor *= mix(vec3(1.), vec3(0.50, 0.57, 0.70), furtivo);

    let esc = select(0.62, 0.24, grande);  // tamanho dos símbolos em relação à altura
    let eu = gira(d.eu - d.centro, d.giro) / m;
    let p = gira(q - eu, -(d.giro - d.olhar)) / esc; // no espaço do jogador, frente para cima
    let ep = e / esc;
    let rp = length(p);
    // cone de visão
    let cone = smoothstep(-0.02, 0.02, -p.y * 0.62 - abs(p.x)) * (1. - smoothstep(0.08, 0.66, rp));
    cor += vec3(0.24, 0.27, 0.20) * cone * 0.9;

    // os zumbis à vista, e por uns segundos o último lugar de quem saiu dela. Agachado, também o que cada um vê: em vermelho, e cortado pelo que esconde
    var marca = 9.;                    // a gota do zumbi mais perto deste ponto, e a cor dela
    var tinta = vec3(0.);
    var forca = 0.;
    if !grande {
        var leque = 0.;
        for (var i = 0u; i < 12u; i++) {
            let z = d.zumbis[i];
            if z.w < 0.5 { continue; }
            let o = d.olhos[u32(z.w) - 1u];
            let dl = w - z.xy;
            let longe = length(dl);
            let alc = d.furtivo.y * o.z;
            let fz = d.forcas[i / 4u][i % 4u];
            if furtivo > 0.003 && longe < alc + px * 2. {
                // na frente dele, até onde a vista alcança; ou encostado, que ele nota até de costas
                let lado = (dot(vec2(-sin(z.z), -cos(z.z)), dl) - o.x * longe) / sqrt(1. - o.x * o.x);
                var ve = max(smoothstep(-px, px, lado), 1. - smoothstep(-px, px, longe - o.y)) * (1. - smoothstep(-px, px, longe - alc));
                let fa = fract(atan2(dl.y, dl.x) / 6.2831853 + 1.) * 64.;
                let r0 = u32(fa) % 64u;
                let r1 = (r0 + 1u) % 64u;
                let fb = clamp(longe / max(d.alcances[i / 4u][i % 4u], 0.01) * 16. - 0.5, 0., 15.);
                let b0 = u32(fb);
                let b1 = min(b0 + 1u, 15u);
                let livre = mix(mix(visto(i, r0, b0), visto(i, r1, b0), fract(fa)), mix(visto(i, r0, b1), visto(i, r1, b1), fract(fa)), fract(fb));
                ve *= smoothstep(0.35, 0.65, livre);
                leque = max(leque, ve * fz * select(0.78, 1., z.w > 2.5));
            }
            // a gota aponta para onde ele olha
            let gz = gira(q - gira(z.xy - d.centro, d.giro) / m, z.z - d.giro) / (esc * 0.4);
            let gota = min(length(gz) - 0.095, max(abs(gz.x) * 1.9 - (gz.y + 0.21) * 0.95, gz.y));
            if gota < marca { marca = gota; forca = fz; tinta = mix(vec3(1., 0.56, 0.40), vec3(1., 0.16, 0.10), (z.w - 1.) * 0.5); }
        }
        cor = mix(cor, vec3(1., 0.12, 0.07), leque * 0.5 * furtivo);
    }

    // até onde vai o barulho: uma onda sai de onde ele foi feito, para no limite e some, por baixo da seta
    if !grande { for (var i = 0; i < 3; i++) {
        let o = d.ondas[i];
        let pes = i == 0;
        let vive = 1. - smoothstep(0.60, select(1.9, 1.15, pes), o.w);
        if vive <= 0. || o.z <= 0. { continue; }
        let ate = distance(w, o.xy);
        let frente = o.z * (1. - pow(1. - clamp(o.w / select(0.45, 0.36, pes), 0., 1.), 3.));
        let tom = mix(vec3(1.0, 0.86, 0.46), vec3(1.0, 0.40, 0.10), smoothstep(6., 26., o.z));
        let dentro = 1. - smoothstep(-px, px, ate - frente);
        cor = mix(cor, tom, dentro * vive * (0.07 + 0.12 * smoothstep(frente * 0.5, frente, ate)));
        cor = mix(cor, tom, (1. - smoothstep(px * 0.5, px * 1.5, abs(ate - o.z))) * vive * select(0.30, 0.50, pes));
        cor = mix(cor, tom, (1. - smoothstep(px * 0.7, px * 1.9, abs(ate - frente))) * vive * 0.70);
    } }

    // onde ele acordou (anel claro) e a saída do fim (disco verde que pulsa). O que está fora da vista fica preso na beira e dá o rumo
    for (var i = 0; i < 3; i++) {
        let mk = d.marcas[i];
        if mk.z <= 0. { continue; }
        var pm = gira(mk.xy - d.centro, d.giro) / m;
        let longe = length(pm);
        if !grande && longe > 0.78 { pm *= 0.78 / longe; }
        if grande { pm = clamp(pm, vec2(0.07 - asp, -0.93), vec2(asp - 0.07, 0.93)); }
        let dm = length(q - pm) / esc;
        if i == 0 {
            cor = cobre(cor, vec3(0.01), abs(dm - 0.085) - 0.042, ep);
            cor = cobre(cor, vec3(0.93, 0.95, 0.96), abs(dm - 0.085) - 0.022, ep);
        } else if i == 2 {
            // a bolsa: um saco dourado de boca aberta, com a corda no pescoço e um halo que respira
            let b = (q - pm) / esc / 1.25;
            let saco = length((b - vec2(0., 0.035)) * vec2(1., 1.12)) - 0.088;
            let boca = max(abs(b.x) - (0.030 - (b.y + 0.050) * 0.62), abs(b.y + 0.085) - 0.036);
            let forma = min(saco, boca);
            cor = mix(cor, vec3(1., 0.76, 0.16), (1. - smoothstep(0.02, 0.15, forma)) * (0.34 + 0.16 * sin(globais.time * 2.6)));
            cor = cobre(cor, vec3(0.01), forma - 0.024, ep);
            cor = cobre(cor, mix(vec3(1., 0.80, 0.20), vec3(0.86, 0.56, 0.06), step(0.02, b.x)), forma, ep);
            cor = cobre(cor, vec3(0.30, 0.17, 0.02), max(abs(b.x) - 0.040, abs(b.y + 0.048) - 0.010), ep);
        } else {
            let pulso = fract(globais.time * 0.6);
            cor = mix(cor, vec3(0.36, 0.95, 0.48), (1. - smoothstep(0., ep * 2., abs(dm - 0.12 - 0.17 * pulso) - 0.012)) * (1. - pulso) * 0.85);
            cor = cobre(cor, vec3(0.01), dm - 0.120, ep);
            cor = cobre(cor, vec3(0.10, 0.66, 0.26), dm - 0.098, ep);
            cor = cobre(cor, vec3(0.93, 1., 0.94), dm - 0.036, ep);
        }
    }

    cor = mix(cor, cobre(cobre(cor, vec3(0.01), marca - 0.05, ep * 2.), tinta, marca, ep * 2.), forca);
    // seta do jogador
    let s = max(p.y - 0.085, abs(p.x) * 1.75 - (p.y + 0.125) * 0.95);
    let seta = max(s, 0.050 - length(p - vec2(0., 0.125)));
    cor = cobre(cor, vec3(0.01), seta - 0.034, ep);
    cor = cobre(cor, mix(vec3(1., 0.80, 0.16), vec3(0.85, 0.55, 0.06), step(0., p.x)), seta, ep);

    if grande {
        let vi = in.uv * (1. - in.uv);
        cor *= 0.62 + 0.38 * smoothstep(0., 0.035, min(vi.x, vi.y));
        return vec4(cor, 1.);
    }
    // vidro, aro e o N do norte
    cor *= 1. - 0.45 * smoothstep(0.55, 0.88, r);
    let luz = 0.5 + 0.5 * dot(q / max(r, 0.001), normalize(vec2(-0.6, -0.8)));
    let aro = mix(vec3(0.12, 0.14, 0.15), vec3(0.62, 0.68, 0.67), smoothstep(0.30, 0.95, luz));
    cor = mix(cor, vec3(0.006), smoothstep(0.875 - e, 0.875, r));
    cor = mix(cor, aro, smoothstep(0.895, 0.895 + e, r));
    cor = mix(cor, vec3(0.006), smoothstep(0.945, 0.945 + e, r));
    var alfa = (1. - smoothstep(0.97 - e, 0.97, r)) * 0.96;
    let n = gira(vec2(0., -0.905), d.giro);
    let nn = q - n;
    let dn = length(nn);
    cor = cobre(cor, vec3(0.006), dn - 0.085, e);
    cor = cobre(cor, vec3(0.88, 0.22, 0.14), dn - 0.066, e);
    alfa = max(alfa, 1. - smoothstep(0.085, 0.085 + e, dn));
    let letra = min(max(abs(abs(nn.x) - 0.024) - 0.0085, abs(nn.y) - 0.036), max(abs(nn.x - nn.y * 0.667) - 0.010, abs(nn.y) - 0.036));
    cor = cobre(cor, vec3(1., 0.97, 0.90), letra, e);
    return vec4(cor, alfa);
}
