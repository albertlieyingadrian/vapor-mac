#include <metal_stdlib>
kernel void probe(device uint *r [[buffer(0)]], uint index [[thread_position_in_grid]]) { r[index] = index; }
