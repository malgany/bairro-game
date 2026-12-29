// Abre o vértice compactado da malha (ver malha.rs) e o entrega ao toon.wgsl como o Bevy entregava o vértice inteiro.
// São 24 bytes: o lugar, a normal em quatro, o uv em dois números de 16 bits e a cor em sRGB com o tipo de material.
// O resto é o vértice padrão do Bevy (mesh.wgsl), com as mesmas contas para o lugar: a profundidade tem que sair igual
// à do passe que vem antes, que continua com o shader dele.
#import bevy_pbr::{
    mesh_functions,
    skinning,
    forward_io::VertexOutput,
    view_transformations::position_world_to_clip,
}

struct Ponto {
    @builtin(instance_index) instance_index: u32,
    @location(0) position: vec3<f32>,
    @location(1) normal: vec4<f32>,
    @location(2) uv: vec2<f32>,
    @location(5) color: vec4<f32>,
#ifdef SKINNED
    @location(6) joint_indices: vec4<u32>,
    @location(7) joint_weights: vec4<f32>,
#endif
}

// A normal: nos três primeiros bytes a direção, com a maior medida marcada com 127 (ela vale 126,4, que é até onde
// as outras duas chegam); no quarto, em quinze avos, o que as outras duas perderam no arredondamento (`nor8` em
// malha.rs). Sai sem acertar o tamanho.
fn normal_inteira(n: vec4<f32>) -> vec3<f32> {
    let c = round(n.xyz * 127.);
    let w = i32(round(n.w * 127.)) + 112;
    let a = f32(w % 15 - 7) / 15.;
    let b = f32(w / 15 - 7) / 15.;
    if abs(c.x) == 127. { return vec3<f32>(sign(c.x) * 126.4, c.y + a, c.z + b); }
    if abs(c.y) == 127. { return vec3<f32>(c.x + a, sign(c.y) * 126.4, c.z + b); }
    return vec3<f32>(c.x + a, c.y + b, sign(c.z) * 126.4);
}

// De sRGB, como a cor é guardada, para linear, como o toon.wgsl faz as contas: a fórmula que o Bevy usava ao montar a malha.
// O branco puro sai 1 exato, porque o chão usa a cor do vértice como marca (ver gerador.rs).
fn cor_linear(c: vec3<f32>) -> vec3<f32> {
    let alto = pow((c + 0.055) / 1.055, vec3<f32>(2.4));
    return select(select(alto, c / 12.92, c <= vec3<f32>(0.04045)), vec3<f32>(1.), c >= vec3<f32>(1.));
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

#ifdef SKINNED
    out.world_normal = skinning::skin_normals(world_from_local, normal_inteira(v.normal));
#else
    out.world_normal = mesh_functions::mesh_normal_local_to_world(normal_inteira(v.normal), v.instance_index);
#endif

    out.world_position = mesh_functions::mesh_position_local_to_world(world_from_local, vec4<f32>(v.position, 1.0));
    out.position = position_world_to_clip(out.world_position.xyz);

    // o quarto byte da cor: o tipo nos cinco bits de baixo e, nos três de cima, a escala do uv (`uv16` em malha.rs)
    let k = u32(round(v.color.a * 255.));
    out.uv = round(v.uv * 65535.) * (f32(1u << (2u * (k >> 5u))) / 32768.);
    out.color = vec4<f32>(cor_linear(v.color.rgb), f32(k & 31u) / 32.);

#ifdef VERTEX_OUTPUT_INSTANCE_INDEX
    out.instance_index = v.instance_index;
#endif

#ifdef VISIBILITY_RANGE_DITHER
    out.visibility_range_dither = mesh_functions::get_visibility_range_dither_level(
        v.instance_index, mesh_world_from_local[3]);
#endif

    return out;
}
