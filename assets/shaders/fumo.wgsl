// A nuvem da bomba de fumaça: uma camada baixa, rente ao chão, que se espalha andando e contorna parede (ver bombas.rs).
// Cada ponto da tela anda por dentro da camada e soma o quanto de fumaça há no caminho até o que está atrás dela.
#import bevy_pbr::{
    mesh_view_bindings as vista,
    prepass_utils,
    forward_io::VertexOutput,
    view_transformations::{frag_coord_to_ndc, position_ndc_to_world},
}

struct Nuvem {
    meio: vec4<f32>, // onde caiu e o lado da grade, em metros
    ritmo: vec4<f32>, // quando caiu, em quantos metros a frente para, quantos passos dá cada ponto da tela e quanto dura
    alto: vec4<f32>, // o chão mais baixo e o mais alto da nuvem, a altura da camada e o raio
}
@group(#{MATERIAL_BIND_GROUP}) @binding(0) var<uniform> nuvem: Nuvem;
// por lugar: quantos metros a fumaça anda até ali, a altura do chão a partir de onde caiu e se é vão livre
@group(#{MATERIAL_BIND_GROUP}) @binding(1) var grade: texture_2d<f32>;
@group(#{MATERIAL_BIND_GROUP}) @binding(2) var grade_s: sampler;
@group(#{MATERIAL_BIND_GROUP}) @binding(3) var novelo: texture_3d<f32>;
@group(#{MATERIAL_BIND_GROUP}) @binding(4) var novelo_s: sampler;

fn idade() -> f32 { let t = vista::globals.time - nuvem.ritmo.x; return select(t, t + 3600., t < -1.); }

// o monte de bolotas naquele lugar do chão, de 0 a 1: é ele que dá a altura da fumaça ali
fn bolota(v: vec2<f32>, t: f32) -> f32 {
    let a = textureSampleLevel(novelo, novelo_s, vec3(v.x * 0.105 + t * 0.010, t * 0.022, v.y * 0.105 + t * 0.006), 0.).r;
    let b = textureSampleLevel(novelo, novelo_s, vec3(v.x * 0.26 - t * 0.014, 0.5 - t * 0.040, v.y * 0.26 + t * 0.010), 0.).r;
    return smoothstep(0.30, 0.68, a * 0.62 + b * 0.38);
}
// x: quanto de fumaça há no ponto; y: o claro e escuro dela; z: a altura acima da camada
fn fumo(p: vec3<f32>, t: f32, frente: f32, resta: f32) -> vec3<f32> {
    let v = p.xz - nuvem.meio.xz;
    let g = textureSampleLevel(grade, grade_s, v / nuvem.meio.w + 0.5, 0.);
    let h = p.y - nuvem.meio.y - g.y;
    let sobra = h - nuvem.alto.z;
    if sobra > 0.12 || g.z < 0.1 { return vec3(0., 0., sobra); }
    // dois novelos que passam um pelo outro devagar: as bolotas mudam de forma sem correr para um lado só
    let a = textureSampleLevel(novelo, novelo_s, vec3(p.x * 0.085 + t * 0.011, h * 0.16 - t * 0.020, p.z * 0.085 + t * 0.006), 0.).r;
    let b = textureSampleLevel(novelo, novelo_s, vec3(p.x * 0.21 - t * 0.016, h * 0.38 - t * 0.045, p.z * 0.21 + t * 0.012), 0.).r;
    let n = a * 0.66 + b * 0.34;
    let topo = nuvem.alto.z * (0.36 + 0.72 * bolota(p.xz, t));
    let chega = smoothstep(0., 3.5, frente - g.x - (n - 0.5) * 3.);
    let beira = 1. - smoothstep(nuvem.alto.w - 4.5, nuvem.alto.w, length(v) + (n - 0.5) * 3.);
    let d = (1. - smoothstep(topo - 0.24, topo + 0.05, h)) * smoothstep(0.15, 0.55, g.z) * chega * beira * (0.45 + 1.1 * smoothstep(0.34, 0.62, n)) * smoothstep(1. - resta - 0.15, 1. - resta + 0.15, n * 0.8 + 0.1 + resta * 0.3);
    return vec3(d, clamp(h / max(topo, 0.1), 0., 1.) * 0.55 + (n - 0.5) * 1.5, sobra);
}

struct Hora { noite: f32, ocaso: f32 }
@fragment
fn fragment(in: VertexOutput) -> @location(0) vec4<f32> {
    let t = idade();
    let olho = vista::view.world_position.xyz;
    let d = normalize(in.world_position.xyz - olho);
    let frente = nuvem.ritmo.y * (1. - exp(-t / 2.2));
    let resta = 1. - smoothstep(nuvem.ritmo.w - 6., nuvem.ritmo.w, t);
    if resta <= 0. || t < 0. { discard; }
    // até onde se anda: o que já está desenhado ali
    var fim = 1e5;
#ifdef DEPTH_PREPASS
    let z = prepass_utils::prepass_depth(in.position, 0u);
    if z > 0. { fim = distance(position_ndc_to_world(vec3(frag_coord_to_ndc(in.position).xy, z)), olho); }
#endif
    // por onde o olhar entra na caixa da nuvem e por onde sai
    let meia = vec3(nuvem.alto.w, 0., nuvem.alto.w);
    let mn = vec3(nuvem.meio.x - meia.x, nuvem.alto.x - 0.1, nuvem.meio.z - meia.z);
    let mx = vec3(nuvem.meio.x + meia.x, nuvem.alto.y + nuvem.alto.z + 0.12, nuvem.meio.z + meia.z);
    let inv = 1. / select(d, vec3(1e-5), abs(d) < vec3(1e-5));
    let a = (mn - olho) * inv; let b = (mx - olho) * inv;
    let de = max(max(max(min(a.x, b.x), min(a.y, b.y)), min(a.z, b.z)), 0.05);
    fim = min(fim, min(min(max(a.x, b.x), max(a.y, b.y)), max(a.z, b.z)));
    if fim <= de { discard; }
    // começa cada ponto da tela num lugar um pouco diferente: some o degrau entre um passo e outro
    let grao = fract(52.9829189 * fract(dot(floor(in.position.xy), vec2(0.06711056, 0.00583715))));
    let cai = max(-d.y, 0.) + 0.22; // quanto a altura acima da fumaça pode diminuir por metro andado, contando a ladeira
    let n = i32(nuvem.ritmo.z);
    var x = de; var passa = 1.; var tom = 0.; var pele = 0.;
    var s = fumo(olho + d * x, t, frente, resta);
    for (var i = 0; i < n; i++) {
        // acima da camada pula até perto dela; dentro, anda de pouco em pouco, e mais largo ao longe
        let l = max(s.z / cai, 0.22 + x * 0.045) ;
        let y = x + l * select(1., 0.35 + 0.65 * grao, i == 0);
        if y >= fim { break; }
        x = y;
        s = fumo(olho + d * x, t, frente, resta);
        if s.x > 0.002 {
            let q = exp(-s.x * 0.62 * min(l, 0.22 + x * 0.045));
            tom += passa * (1. - q) * s.y;
            passa *= q;
            if pele == 0. && passa < 0.72 { pele = x; } // onde a fumaça começa a tapar: é a pele dela que pega o sol
            if passa < 0.08 { break; }
        }
    }
    let cheio = 1. - passa;
    if cheio < 0.01 { discard; }
    // duas cores, como tudo no jogo: a parte clara em cima das bolotas e a sombra embaixo
    let ceu = vista::lights.ambient_color;
    let sol = vista::lights.directional_lights[0].color;
    let q = olho + d * select(pele, x, pele == 0.);
    let luz = normalize(vista::lights.directional_lights[0].direction_to_light.xz + vec2(0.001, 0.));
    // o lado da bolota virado para o sol fica claro; o outro, e o que é fundo entre duas, escuro
    let passo = 0.55 + distance(q, olho) * 0.012;
    let monte = bolota(q.xz, t);
    let ladeira = (monte - bolota(q.xz + luz * passo, t)) / passo;
    let claro = smoothstep(-0.05, 0.05, ladeira * 0.55 + (monte - 0.42) * 0.45) * 0.72 + smoothstep(0.10, 0.20, ladeira * 0.7 + (monte - 0.5) * 0.35) * 0.28;
    let noite = 1. - smoothstep(-0.16, 0., ceu.y);
    var c = mix(vec3(0.235, 0.245, 0.268), vec3(0.50, 0.505, 0.515) * mix(vec3(1.), sol.rgb, 0.18), claro);
    c *= mix(vec3(1.), vec3(0.20, 0.26, 0.38), noite);
    if ceu.w < 0. { c *= vec3(0.30, 0.34, 0.34); } // no esgoto
    return vec4(c, min(cheio * 0.90, 0.80));
}
