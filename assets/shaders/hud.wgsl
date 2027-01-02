// Peças da interface. p.x diz qual: 0 painel, 1 barra, 2 retrato, 3 ícone, 4 etiqueta, 5 balas, 6 vinheta, 7 fundo do menu, 8 luneta do rifle, 9 setas de troca, 10 silhueta de um homem em pé, 11 cadeado.
#import bevy_render::globals::Globals
#import bevy_ui::ui_vertex_output::UiVertexOutput
struct Dados { p: vec4<f32>, cor: vec4<f32>, dano: vec4<f32> } // dano, na barra: pancada agora, sendo sugada, vazia, e a estamina a mais que fica na frente; na vinheta: fisgada
@group(0) @binding(1) var<uniform> globais: Globals;
@group(1) @binding(0) var<uniform> d: Dados;
@group(1) @binding(1) var foto: texture_2d<f32>;
@group(1) @binding(2) var foto_s: sampler;

fn lin(r: f32, g: f32, b: f32) -> vec3<f32> { return pow(vec3(r, g, b), vec3(2.2)); }
fn h21(p: vec2<f32>) -> f32 { var q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
fn ruido(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f * f * (3. - 2. * f);
    return mix(mix(h21(i), h21(i + vec2(1., 0.)), u.x), mix(h21(i + vec2(0., 1.)), h21(i + vec2(1., 1.)), u.x), u.y);
}
fn por_cima(a: vec4<f32>, c: vec3<f32>, k: f32) -> vec4<f32> { return vec4(mix(a.rgb, c, k), max(a.a, k)); }
fn seg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 { let v = b - a; return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0., 1.)); }
fn caixa(p: vec2<f32>, c: vec2<f32>, m: vec2<f32>) -> f32 { let a = abs(p - c) - m; return max(a.x, a.y); }
// caixa inclinada: distância em pixels até a borda, negativa dentro
fn inclinada(q: vec2<f32>, tam: vec2<f32>, inc: f32, corte_esq: f32) -> f32 {
    let x0 = corte_esq * (tam.y - q.y);
    let x1 = tam.x - inc * q.y;
    let n = 1. / sqrt(1. + inc * inc);
    return max(max(x0 - q.x, (q.x - x1) * n), max(-q.y, q.y - tam.y));
}
// lê a foto com 9 amostras, para o recuo de tamanho não serrilhar
fn ler(uv: vec2<f32>, e: vec2<f32>) -> vec4<f32> {
    var s = vec4(0.);
    for (var i = -1; i <= 1; i++) { for (var j = -1; j <= 1; j++) { s += textureSampleLevel(foto, foto_s, uv + e * vec2(f32(i), f32(j)) / 3., 0.); } }
    return s / 9.;
}

@fragment
fn fragment(in: UiVertexOutput) -> @location(0) vec4<f32> {
    let tam = in.size;
    let q = in.uv * tam;               // em pixels
    let duv = fwidth(in.uv);
    let u = tam.y;
    let t = globais.time;
    let tipo = i32(round(d.p.x));
    let preto = vec3(0.004, 0.005, 0.007);

    if tipo == 0 {
        // painel escuro de canto cortado, com contorno de tinta e retícula. p.w: contorno da cor dele; p.z: sem a cor no fundo
        let c = min(16., u * 0.22);
        let m = min(q, tam - q);
        let corta = min((q.x + (tam.y - q.y)) , ((tam.x - q.x) + q.y));
        let dd = min(min(m.x, m.y), (corta - c) * 0.7071);
        var o = vec4(0.);
        let fundo = mix(vec3(0.020, 0.025, 0.030), vec3(0.008, 0.010, 0.013), in.uv.y);
        o = por_cima(o, preto, smoothstep(0., 1., dd) * 0.95);
        o = por_cima(o, mix(vec3(0.42, 0.44, 0.42), d.cor.rgb, d.p.w), smoothstep(1.6, 2.4, dd) * mix(0.75, 1., d.p.w));
        let dentro = smoothstep(3.2, 4.2, dd);
        o = mix(o, vec4(fundo, mix(0.80, 0.985, d.p.y)), dentro);
        let g = fract(vec2(q.x + q.y, q.x - q.y) / 7.) - 0.5;
        let ret = (1. - smoothstep(0.14, 0.30, length(g))) * smoothstep(0.35, 1.15, in.uv.x * 0.5 + in.uv.y * 0.7);
        o = vec4(o.rgb + ret * dentro * vec3(0.022, 0.026, 0.030), o.a);
        o = vec4(o.rgb + dentro * d.cor.rgb * d.p.w * (1. - d.p.z) * 0.10 * (1. - in.uv.y), o.a);
        return o;
    }
    if tipo == 12 {
        // lugar marcado no mercado: contorno grosso, fundo da cor dele e um risco de "certo" no canto. p.y: com o cursor em cima
        let c = min(16., u * 0.22);
        let m = min(q, tam - q);
        let corta = min((q.x + (tam.y - q.y)) , ((tam.x - q.x) + q.y));
        let dd = min(min(m.x, m.y), (corta - c) * 0.7071);
        var o = vec4(0.);
        o = por_cima(o, preto, smoothstep(0., 1., dd) * 0.95);
        o = por_cima(o, mix(d.cor.rgb, vec3(1., 0.96, 0.84), d.p.y), smoothstep(1.2, 2.0, dd));
        o = mix(o, vec4(d.cor.rgb * mix(0.20, 0.30, d.p.y), 0.97), smoothstep(4.4, 5.4, dd));
        return o;
    }
    if tipo == 1 {
        // barra inclinada com gomos, brilho e rastro do que foi perdido
        let inc = 0.62;
        let dd = -inclinada(q, tam, inc, 0.);
        var o = vec4(0.);
        // perdendo vida, o contorno fica vermelho e pulsa
        let bate = 0.5 + 0.5 * sin(t * 8.);
        let vivo = vec3(0.95, 0.035, 0.02);
        o = por_cima(o, mix(preto, vivo, max(d.dano.x, max(d.dano.y, d.dano.z) * mix(0.25, 0.85, bate))), smoothstep(0., 1., dd) * 0.96);
        let b = max(2.5, u * 0.14);
        let dentro = smoothstep(b, b + 1., dd);
        o = mix(o, vec4(mix(vec3(0.018, 0.022, 0.026), vivo, d.dano.z * (0.012 * bate + 0.10 * d.dano.x)), 0.92), dentro);
        let larg = tam.x - inc * u - b;
        let xi = (q.x - b + inc * q.y) / (larg + inc * u - b);
        let baixo = d.p.w;
        var c = d.cor.rgb;
        c = mix(c, vec3(0.75, 0.04, 0.03), baixo);
        // a estamina a mais do tênis de corrida, na frente da outra
        let extra = (1. - smoothstep(d.dano.w - 0.5 / larg, d.dano.w + 0.5 / larg, xi)) * step(0.002, d.dano.w);
        c = mix(c, vec3(0.42, 0.09, 0.90), extra);
        c *= 1. + 0.35 * baixo * sin(t * 7.);
        // sugada: listras vermelhas correm da ponta para o começo, e somem no caminho
        let listra = smoothstep(0.42, 0.58, abs(fract((q.x + inc * q.y) / (u * 0.95) + t * 1.5) - 0.5) * 2.);
        c = mix(c, mix(vivo * 0.75, vec3(0.16, 0.004, 0.004), baixo), d.dano.y * listra * mix(0.10, 0.92, smoothstep(d.p.y - 0.50, d.p.y, xi)));
        c = mix(c, vec3(1., 0.30, 0.20), d.dano.x * 0.75);
        c = c * mix(1.30, 0.62, smoothstep(0.30, 0.72, in.uv.y));
        c += vec3(0.30) * (1. - smoothstep(0.02, 0.10, abs(in.uv.y - 0.27))) * 0.55;
        c = mix(c, c * 0.72, step(0.5, ruido(vec2(q.x * 0.10, q.y * 0.25))) * 0.35);
        let passa = 1. - smoothstep(0., 0.05, abs(fract(t * 0.16) * 1.7 - 0.2 - xi));
        c += passa * 0.22;
        let cheio = 1. - smoothstep(d.p.y - 0.5 / larg, d.p.y + 0.5 / larg, xi);
        let rastro = 1. - smoothstep(d.p.z - 0.5 / larg, d.p.z + 0.5 / larg, xi);
        o = vec4(mix(o.rgb, mix(vec3(1., 0.06, 0.03), vec3(1., 0.72, 0.50), max(baixo, d.dano.x)), rastro * dentro), o.a);
        o = vec4(mix(o.rgb, c, cheio * dentro), o.a);
        let ponta = (1. - smoothstep(0., 2.5 / larg, abs(xi - d.p.y))) * dentro * step(0.01, d.p.y);
        o = vec4(mix(o.rgb, vec3(1., 0.97, 0.88), ponta * 0.8), o.a);
        let ponta2 = (1. - smoothstep(0., 2.5 / larg, abs(xi - d.dano.w))) * dentro * step(0.01, d.dano.w);
        o = vec4(mix(o.rgb, vec3(1., 0.97, 0.88), ponta2 * 0.8), o.a);
        if u > 19. {
            let gomo = abs(fract(xi * 10.) - 0.5);
            o = vec4(mix(o.rgb, preto, smoothstep(0.5 - 9. / larg, 0.5 - 4. / larg, gomo) * dentro * 0.75), o.a);
        }
        return o;
    }
    if tipo == 2 {
        // retrato: tudo que é da foto fica preso dentro do aro
        let c = in.uv * 2. - 1.;
        let r = length(c);
        let e = duv.y * 2.2;
        let ang = atan2(c.y, c.x);
        var o = vec4(0.);
        // arco amarelo do lado esquerdo, por fora
        let arco = smoothstep(0.90 - e, 0.90, r) * (1. - smoothstep(1. - e, 1., r)) * smoothstep(1.62, 1.66, abs(ang));
        let borda_arco = smoothstep(0.87 - e, 0.87, r) * (1. - smoothstep(1. - e * 0.2, 1., r)) * smoothstep(1.57, 1.60, abs(ang));
        o = por_cima(o, preto, borda_arco);
        let alerta = d.p.w;
        o = por_cima(o, mix(d.cor.rgb, vec3(0.85, 0.05, 0.03) * (1. + 0.5 * sin(t * 7.)), alerta), arco * smoothstep(0.915, 0.93, r) * (1. - smoothstep(0.965, 0.98, r)));
        // aro de metal
        o = por_cima(o, preto, 1. - smoothstep(0.86, 0.86 + e, r));
        let luz_aro = 0.5 + 0.5 * dot(normalize(c), normalize(vec2(-0.6, -0.8)));
        let aro = mix(vec3(0.13, 0.15, 0.16), vec3(0.66, 0.70, 0.70), smoothstep(0.35, 0.95, luz_aro));
        o = por_cima(o, aro, 1. - smoothstep(0.835, 0.835 + e, r));
        o = por_cima(o, preto, 1. - smoothstep(0.765, 0.765 + e, r));
        // fundo com raios e retícula, foto por cima
        let raio = 0.735;
        let dentro = 1. - smoothstep(raio, raio + e, r);
        let raios = step(0.5, fract(ang * 9. / 6.2832 + t * 0.012));
        var f = mix(lin(0.42, 0.60, 0.62), lin(0.20, 0.32, 0.36), smoothstep(-0.7, 0.8, c.y));
        f *= 1. + 0.14 * raios * smoothstep(0.1, 0.7, r);
        let g = fract(q / 5.) - 0.5;
        f *= 1. - 0.30 * (1. - smoothstep(0.10, 0.34, length(g))) * smoothstep(-0.2, 0.9, c.y);
        let fo = ler(c / raio * 0.5 + 0.5, duv / raio);
        f = mix(f, fo.rgb / max(fo.a, 0.001), smoothstep(0.02, 0.9, fo.a));
        f = mix(f, vec3(dot(f, vec3(0.3, 0.6, 0.1))) * vec3(1.1, 0.35, 0.30), alerta * (0.45 + 0.2 * sin(t * 7.)));
        f += vec3(0.8, 0.10, 0.05) * d.p.z;                                                // golpe recebido
        f *= 1. - 0.60 * smoothstep(raio * 0.72, raio, r);                                  // sombra do aro
        let vidro = (1. - smoothstep(0., 0.02, abs(length(c - vec2(0.16, 0.22)) - 0.80) - 0.05)) * step(c.x + c.y, -0.35);
        f += vidro * 0.07;
        o = vec4(mix(o.rgb, f, dentro), max(o.a, dentro));
        return o;
    }
    if tipo == 3 {
        // ícone com contorno claro e sombra
        let e = duv;
        let k = 1. + d.p.y * 0.10;
        let uv = (in.uv - 0.5) / k + 0.5 + vec2(-d.p.y * 0.05, d.p.y * 0.03);
        let f = ler(uv, e);
        var som = 0.; var fora = 0.;
        for (var i = 0; i < 8; i++) {
            let a = f32(i) * 0.7854;
            fora = max(fora, textureSampleLevel(foto, foto_s, uv + vec2(cos(a), sin(a)) * e * 2.2, 0.).a);
            som = max(som, textureSampleLevel(foto, foto_s, uv + vec2(-3., -4.) * e + vec2(cos(a), sin(a)) * e * 1.5, 0.).a);
        }
        var o = vec4(preto, som * 0.55);
        o = por_cima(o, mix(vec3(0.60, 0.62, 0.58), d.cor.rgb, 0.4), smoothstep(0.3, 0.8, fora) * 0.85);
        o = vec4(mix(o.rgb, f.rgb / max(f.a, 0.001) * 1.25, smoothstep(0.1, 0.9, f.a)), max(o.a, f.a));
        o = o * vec4(1., 1., 1., mix(1., 0.35, d.p.z));
        // barrinhas de uso em cima da foto: as que restam acesas, as gastas só no contorno
        if d.p.w > 0.5 {
            let n = d.p.w - 1.;
            let larg = min(tam.x * 0.17, 26.); let alt = max(tam.y * 0.075, 4.); let vao = larg * 0.22;
            for (var i = 0; i < 3; i++) {
                let c = vec2(tam.x * 0.5 + (f32(i) - 1.) * (larg + vao), tam.y * 0.15);
                let b = abs(q - c) - vec2(larg, alt) * 0.5;
                let dd = max(b.x, b.y);
                o = por_cima(o, preto, (1. - smoothstep(0.8, 1.8, dd)) * 0.9);
                let cheia = f32(i) < n - 0.5;
                o = por_cima(o, select(vec3(0.16, 0.17, 0.18), vec3(0.95, 0.54, 0.06), cheia), 1. - smoothstep(-0.8, 0.2, dd));
            }
        }
        return o;
    }
    if tipo == 4 {
        let dd = -inclinada(q, tam, 0.62, d.p.y);
        return vec4(mix(preto, d.cor.rgb, d.p.w), smoothstep(0., 1., dd) * d.cor.a);
    }
    if tipo == 5 {
        // um cartucho por bala no pente
        let n = d.p.z;
        let w = tam.x / n;
        let i = floor(q.x / w);
        let x = (fract(q.x / w) - 0.5) * w;
        let y = q.y;
        let l = w * 0.27;
        let topo = u * 0.36;
        let bico = select(abs(x) - l, length(vec2(x, (y - topo) * 0.42)) - l, y < topo);
        let corpo = max(bico, max(y - u + 1., 1. - y));
        let tem = step(i + 0.5, d.p.y * n);
        var c = mix(lin(0.93, 0.72, 0.30), lin(0.62, 0.42, 0.16), smoothstep(-l, l, x));
        c = mix(c, lin(0.80, 0.50, 0.32), step(y, topo));
        c = mix(c, vec3(0.9), (1. - smoothstep(0., 0.8, abs(x + l * 0.45))) * 0.35);
        c = mix(c, preto, (1. - smoothstep(0., 1., abs(y - u * 0.86))) * 0.8);
        let a = 1. - smoothstep(-0.3, 0.7, corpo);
        let b = 1. - smoothstep(0.7, 1.7, corpo);
        return mix(vec4(vec3(0.10), a * 0.55), vec4(mix(preto, c, a), b), tem);
    }
    if tipo == 7 {
        // fundo do menu: faixa escura inclinada que entra pela esquerda, com filete amarelo e retícula na beira
        let k = min(tam.x / 1280., tam.y / 800.);
        let vem = 1. - pow(1. - d.p.y, 3.);
        let dd = (mix(-60., 456., vem) * k - 0.16 * (q.y - 0.5 * u) - q.x) * 0.987;
        var o = vec4(preto, 0.46 * vem);
        let passo = 11. * k;
        let g = fract(vec2(q.x + q.y, q.x - q.y) * 0.7071 / passo) - 0.5;
        let r = 0.66 * (1. - smoothstep(0., 92. * k, -dd));
        o = por_cima(o, preto, (1. - smoothstep(r - 0.7 / passo, r + 0.7 / passo, length(g))) * 0.86 * step(0.02, r));
        let dentro = smoothstep(-0.7, 0.7, dd);
        o = mix(o, vec4(mix(vec3(0.010, 0.013, 0.016), vec3(0.003, 0.004, 0.005), in.uv.y), 0.955), dentro);
        let trama = (1. - smoothstep(0.10, 0.26, length(g))) * smoothstep(0.35, 1., in.uv.y);
        o = vec4(o.rgb + trama * dentro * vec3(0.010, 0.012, 0.014), o.a);
        let fio = smoothstep(5. * k - 0.7, 5. * k + 0.7, dd) * (1. - smoothstep(9. * k - 0.7, 9. * k + 0.7, dd));
        return por_cima(o, d.cor.rgb, fio);
    }
    if tipo == 8 {
        // luneta: preto em volta de um círculo, com a beira do vidro escurecida, fios finos no meio e grossos na beira, e um ponto vermelho. p.y: quanto ela já chegou ao olho
        let c = (q - tam * 0.5) / u;
        let r = length(c);
        let raio = 0.44;
        let px = 1. / u;
        var o = vec4(preto, smoothstep(raio - px * 1.5, raio + px * 1.5, r));
        o = por_cima(o, preto, smoothstep(raio * 0.70, raio, r) * 0.60);
        let fio = min(abs(c.x), abs(c.y));
        let longe = max(abs(c.x), abs(c.y));
        let dentro = step(r, raio);
        let fino = (1. - smoothstep(px * 0.6, px * 1.6, fio)) * step(0.012, longe) * dentro;
        let grosso = (1. - smoothstep(px * 2.4, px * 3.6, fio)) * step(0.19, longe) * dentro;
        // traços de distância no fio de baixo
        let passo = abs(fract(c.y / 0.035 + 0.5) - 0.5) * 0.035;
        let traco = (1. - smoothstep(px * 0.6, px * 1.6, passo)) * step(abs(c.x), 0.012) * step(0.02, c.y) * step(c.y, 0.16);
        o = por_cima(o, preto, max(max(fino, traco) * 0.88, grosso));
        o = por_cima(o, vec3(0.85, 0.05, 0.03), 1. - smoothstep(px * 1.5, px * 2.7, r));
        return vec4(o.rgb, o.a * d.p.y);
    }
    if tipo == 9 {
        // duas setas, uma para cada lado, com contorno de tinta
        let c = (in.uv - 0.5) * 2.;
        let s = select(-1., 1., c.y < 0.);
        let p = vec2(c.x * s, abs(c.y) - 0.40);
        let e = min(seg(p, vec2(-0.72, 0.), vec2(0.66, 0.)), min(seg(p, vec2(0.70, 0.), vec2(0.38, -0.28)), seg(p, vec2(0.70, 0.), vec2(0.38, 0.28))));
        let px = 2. / u;
        var o = vec4(preto, (1. - smoothstep(0.10 + px, 0.10 + px * 2.2, e)) * 0.9);
        return por_cima(o, d.cor.rgb, 1. - smoothstep(0.10 - px * 0.5, 0.10 + px * 0.5, e));
    }
    if tipo == 10 {
        // sombra de um homem de frente, atrás dos lugares da roupa: medidas em alturas dele
        let p = vec2(abs(q.x - tam.x * 0.5), q.y) / u;
        var e = length((p - vec2(0., 0.078)) * vec2(1.18, 1.)) - 0.064;
        e = min(e, seg(p, vec2(0., 0.12), vec2(0., 0.18)) - 0.030);
        e = min(e, seg(p, vec2(0., 0.205), vec2(0.088, 0.212)) - 0.038);
        e = min(e, seg(p, vec2(0.040, 0.23), vec2(0.028, 0.44)) - 0.068);
        e = min(e, seg(p, vec2(0.030, 0.47), vec2(0.040, 0.50)) - 0.066);
        e = min(e, seg(p, vec2(0.104, 0.215), vec2(0.134, 0.37)) - 0.027);
        e = min(e, seg(p, vec2(0.134, 0.37), vec2(0.146, 0.51)) - 0.021);
        e = min(e, seg(p, vec2(0.147, 0.53), vec2(0.146, 0.555)) - 0.024);
        e = min(e, seg(p, vec2(0.052, 0.52), vec2(0.060, 0.73)) - 0.046);
        e = min(e, seg(p, vec2(0.060, 0.73), vec2(0.062, 0.93)) - 0.033);
        e = min(e, seg(p, vec2(0.064, 0.955), vec2(0.088, 0.965)) - 0.027);
        let dd = -e * u;
        let g = fract(vec2(q.x + q.y, q.x - q.y) / 7.) - 0.5;
        let ret = (1. - smoothstep(0.14, 0.30, length(g))) * in.uv.y;
        var o = vec4(0.);
        o = por_cima(o, d.cor.rgb * 0.45, smoothstep(-0.7, 0.7, dd) * 0.85);
        o = por_cima(o, mix(vec3(0.075, 0.085, 0.092), vec3(0.030, 0.035, 0.040), in.uv.y) + ret * 0.02, smoothstep(1.4, 2.6, dd));
        return o;
    }
    if tipo == 11 {
        // cadeado e o tracejado que sai dele para as duas armas. p.y: fechado; p.z: mouse em cima. Medidas num quadro de 30 por 72
        let e = u / 72.;
        let p = q / e;
        let m = 0.5 / e; // meio pixel da tela
        let cor = mix(d.cor.rgb * mix(0.62, 1., d.p.y), mix(vec3(1.), d.cor.rgb * 1.25, d.p.y), d.p.z);
        // o tracejado é um pedaço de círculo, da beira de uma arma à da outra, que passa por trás do cadeado
        let v = p - vec2(54.5, 36.);
        // quatro traços iguais para cima e quatro para baixo, contados do meio: o último encosta na arma
        let passo = abs(atan2(v.y, -v.x)) * 39.5 - 16.5;
        let traco = abs(passo - clamp(round((passo - 1.7) / 5.23), 0., 3.) * 5.23 - 1.7) - 1.7;
        let linha = max(abs(length(v) - 39.5) - 0.85, traco);
        // o arco: fechado, as duas pernas entram no corpo; aberto, ele sobe e só a da esquerda fica
        let c = p - vec2(15., mix(29., 31., d.p.y));
        var g = select(99., abs(length(c) - 5.), c.y <= 0.);
        g = min(g, seg(c, vec2(-5., 0.), vec2(-5., 8.)));
        g = min(g, seg(c, vec2(5., 0.), vec2(5., mix(2., 8., d.p.y)))) - 1.35;
        let b = abs(p - vec2(15., 41.5)) - vec2(7.6, 5.6);
        let corpo = length(max(b, vec2(0.))) + min(max(b.x, b.y), 0.) - 1.;
        let tudo = min(g, corpo);
        // contorno escuro, como o das outras peças
        var o = vec4(0.);
        o = por_cima(o, vec3(0.02), (1. - smoothstep(-m, m + 0.6, min(tudo - 1.1, linha - 0.6))) * 0.75);
        o = por_cima(o, cor, 1. - smoothstep(-m, m, min(tudo, linha)));
        let furo = min(length(p - vec2(15., 40.5)) - 1.7, seg(p, vec2(15., 40.5), vec2(15., 44.2)) - 0.8);
        return por_cima(o, vec3(0.03), 1. - smoothstep(-m, m, furo));
    }
    // vinheta: cansaço escurece, pouca vida avermelha
    let c = (in.uv * 2. - 1.) * vec2(1., 0.92);
    let k = smoothstep(0.62, 1.45, length(c));
    let pulso = 0.75 + 0.25 * sin(t * 6.);
    let o = vec4(mix(preto, vec3(0.40, 0.01, 0.01), d.p.z), k * clamp(d.p.y + d.p.z * pulso, 0., 0.85));
    // machucado agora: vermelho no corte, azul claro que falha no choque
    let falha = select(1., 0.55 + 0.45 * step(0.35, h21(vec2(floor(t * 24.), 3.))), d.p.w < 0.);
    let dor = smoothstep(0., 0.8, abs(d.p.w)) * falha;
    let cor = select(vec3(0.46, 0.012, 0.012), vec3(0.36, 0.70, 0.95), d.p.w < 0.);
    let ferido = por_cima(o, cor, smoothstep(0.50, 1.30, length(c)) * dor * 0.80);
    // fome ou sede tirando vida: a tela toda pisca de leve, mais forte na beira
    let f = d.dano.x * d.dano.x;
    return por_cima(ferido, vec3(0.62, 0.012, 0.010), f * mix(0.07, 0.52, smoothstep(0.35, 1.25, length(c))));
}
