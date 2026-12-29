// O mesmo vértice compactado (ver malha.rs e toon_ponto.wgsl), no passe que vem antes: o da profundidade e das normais,
// de onde sai o contorno preto, e o das sombras. É o vértice desse passe no Bevy (prepass.wgsl), com a normal aberta
// inteira, igual à do toon_ponto.wgsl. O uv e a cor seguem como estão guardados: aqui ninguém os lê.
#import bevy_pbr::{
    mesh_functions,
    prepass_io::VertexOutput,
    skinning,
    view_transformations::position_world_to_clip,
}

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
    out.position = position_world_to_clip(out.world_position.xyz);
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
