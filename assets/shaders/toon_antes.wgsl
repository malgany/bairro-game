// O mesmo vértice compactado (ver malha.rs e toon_ponto.wgsl), no passe que vem antes: o da profundidade e das normais,
// de onde sai o contorno preto, e o das sombras. É o vértice desse passe no Bevy (prepass.wgsl), com a normal aberta
// inteira, igual à do toon_ponto.wgsl. O uv e a cor seguem como estão guardados: aqui ninguém os lê.
#import bevy_pbr::{
    mesh_functions,
    mesh_bindings::mesh,
    prepass_io::VertexOutput,
    skinning,
    mesh_view_bindings as vista,
    view_transformations::position_world_to_clip,
}
#ifdef EXTRA
#import bevy_render::globals::Globals
@group(0) @binding(1) var<uniform> relogio: Globals;
#endif

struct Ponto {
    @builtin(instance_index) instance_index: u32,
    @location(0) position: vec3<f32>,
#ifdef VERTEX_UVS_A
    @location(1) uv: vec2<f32>,
#endif
#ifdef NORMAL_PREPASS_OR_DEFERRED_PREPASS
#ifdef VERTEX_NORMALS
    @location(3) normal: vec4<f32>,
#endif
#endif
#ifdef SKINNED
    @location(5) joint_indices: vec4<u32>,
    @location(6) joint_weights: vec4<f32>,
#endif
#ifdef VERTEX_COLORS
    @location(7) color: vec4<f32>,
#endif
}

// Igual à do toon_ponto.wgsl.
fn normal_inteira(n: vec4<f32>) -> vec3<f32> {
    let c = round(n.xyz * 127.);
    let w = i32(round(n.w * 127.)) + 112;
    let a = f32(w % 15 - 7) / 15.;
    let b = f32(w / 15 - 7) / 15.;
    if abs(c.x) == 127. { return vec3<f32>(sign(c.x) * 126.4, c.y + a, c.z + b); }
    if abs(c.y) == 127. { return vec3<f32>(c.x + a, sign(c.y) * 126.4, c.z + b); }
    return vec3<f32>(c.x + a, c.y + b, sign(c.z) * 126.4);
}

// O muro corta o corpo (recorte.rs): o que passaria do meio dele fica no meio, escondido na grossura. Quem tem ossos traz os muros de perto
// depois deles: na primeira coluna o rumo do muro para o corpo e a distância; na segunda o topo, a subida dele por metro e a que distância o
// corpo está; na terceira onde o muro começa, onde acaba e em que altura do comprimento o corpo está. Só corta o que cruza o muro de verdade,
// e não o que passa pelo lado ou por cima. Mão, arma e boné trazem o muro mais perto apertado no número da malha. Igual no toon_ponto.wgsl.
fn contido(lugar: vec3<f32>, i: u32) -> vec3<f32> {
    var p = lugar;
#ifdef SKINNED
    for (var k = 0u; k < #{MUROS}u; k++) {
#ifdef SKINS_USE_UNIFORM_BUFFERS
        let m = skinning::joint_matrices.data[#{OSSOS}u + k];
#else
        let m = skinning::joint_matrices[mesh[i].current_skin_index + #{OSSOS}u + k];
#endif
        let s = dot(m[0].xy, p.xz) - m[0].z;
        if s >= 0. { continue; }
        let u = vec2(-m[0].y, m[0].x);
        let t = dot(u, p.xz);
        let c = mix(t, m[2].z, -s / (m[1].z - s));
        let topo = m[1].x + m[1].y * (t - m[2].z);
        if p.y > topo || c < m[2].x || c > m[2].y { continue; }
        let q = m[0].xy * m[0].z + u * clamp(t, m[2].x, m[2].y);
        // perto do topo o ponto sobe até ele: assim a pele que continua por cima do muro sai pelo topo, e não esticada pela face de lá
        p = vec3(q.x, select(p.y, topo - 0.01, topo - p.y < 0.3), q.y);
    }
#else
    let n = mesh[i].tag;
    if n != 0u {
        let o = mesh_functions::get_world_from_local(i)[3].xyz;
        let a = f32((n >> 16u) & 32767u) * (6.2831853 / 32768.);
        let r = vec2(cos(a), sin(a));
        let s = dot(r, p.xz - o.xz) + f32(n & 65535u) / 8192. - 4.;
        if s < 0. { p -= vec3(r.x, 0., r.y) * s; }
    }
#endif
    return p;
}

#ifdef EXTRA
// A grama perto da câmera (grama.rs): encolhe ao longe, até sumir no desenho do chão, e balança com o vento. No uv vão o alcance dela
// (em 64 avos de metro; zero no capim dos terrenos, que não encolhe) e a altura do ponto. Igual no toon_ponto.wgsl.
fn relva(p: vec3<f32>, uv: vec2<f32>, olho: vec3<f32>, t: f32) -> vec3<f32> {
    var q = p;
    if uv.x > 0. { let f = smoothstep(uv.x * 38., uv.x * 64., distance(p.xz, olho.xz)); q.y -= uv.y * f + 0.06 * f; }
    let v = sin(t * 1.6 + p.x * 0.55 + p.z * 0.35) * 0.6 + sin(t * 3.1 + p.x * 1.7 - p.z * 1.1) * 0.25;
    return q + vec3(0.86, 0., 0.50) * v * 0.22 * uv.y * min(uv.y * 2.5, 1.);
}

#endif
@vertex
fn vertex(v: Ponto) -> VertexOutput {
    var out: VertexOutput;

    let mesh_world_from_local = mesh_functions::get_world_from_local(v.instance_index);

#ifdef SKINNED
    var world_from_local = skinning::skin_model(
        v.joint_indices,
        v.joint_weights,
        v.instance_index
    );
#else
    var world_from_local = mesh_world_from_local;
#endif

    out.world_position = mesh_functions::mesh_position_local_to_world(world_from_local, vec4<f32>(v.position, 1.0));
    out.world_position = vec4(contido(out.world_position.xyz, v.instance_index), 1.);
#ifdef EXTRA
#ifdef VERTEX_COLORS
#ifdef VERTEX_UVS_A
    let k = u32(round(v.color.a * 255.));
    let q = round(v.uv * 65535.) * (f32(1u << (2u * (k >> 5u))) / 32768.);
    if (k & 31u) == 25u { out.world_position = vec4(relva(out.world_position.xyz, q, vista::view.world_position, relogio.time), 1.); }
#endif
#endif
    out.position = position_world_to_clip(out.world_position.xyz);
#ifdef VERTEX_COLORS
#ifdef VERTEX_UVS_A
    // folha que só faz sombra (grama.rs): aparece para o sol, que vê sem perspectiva, e não para a câmera
    if (k & 31u) == 10u && q.x > 400. && vista::view.clip_from_view[3].w == 0. { out.position = vec4(0., 0., -1., 1.); }
#endif
#endif
#else
    out.position = position_world_to_clip(out.world_position.xyz);
#endif
#ifdef UNCLIPPED_DEPTH_ORTHO_EMULATION
    out.unclipped_depth = out.position.z;
    out.position.z = min(out.position.z, 1.0);
#endif

#ifdef VERTEX_UVS_A
    out.uv = v.uv;
#endif

#ifdef NORMAL_PREPASS_OR_DEFERRED_PREPASS
#ifdef VERTEX_NORMALS
#ifdef SKINNED
    out.world_normal = skinning::skin_normals(world_from_local, normal_inteira(v.normal));
#else
    out.world_normal = mesh_functions::mesh_normal_local_to_world(normal_inteira(v.normal), v.instance_index);
#endif
#endif
#endif

#ifdef VERTEX_COLORS
    out.color = v.color;
#endif

#ifdef MOTION_VECTOR_PREPASS
#ifdef SKINNED
#ifdef HAS_PREVIOUS_SKIN
    let prev_model = skinning::skin_prev_model(v.joint_indices, v.joint_weights, v.instance_index);
#else
    let prev_model = mesh_functions::get_previous_world_from_local(v.instance_index);
#endif
#else
    let prev_model = mesh_functions::get_previous_world_from_local(v.instance_index);
#endif
    out.previous_world_position = mesh_functions::mesh_position_local_to_world(prev_model, vec4<f32>(v.position, 1.0));
#endif

#ifdef VERTEX_OUTPUT_INSTANCE_INDEX
    out.instance_index = v.instance_index;
#endif

#ifdef VISIBILITY_RANGE_DITHER
    out.visibility_range_dither = mesh_functions::get_visibility_range_dither_level(
        v.instance_index, mesh_world_from_local[3]);
#endif

    return out;
}
