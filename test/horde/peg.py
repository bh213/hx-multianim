# The model HordeTest draws: a peg of two joints with an arm that points where it looks, in three levels
# of detail, with five clips, and a post that does not move. python peg.py OUT_DIR writes peg.glb, peg.mid.glb, peg.far.glb, post.glb and painted.glb; what
# the test reads (test/res/horde/*.hmd) is made of them by heaps-gltf:
#   hl build/gltf2hmd.hl peg.glb peg.hmd --sampling 24
import json, struct, sys, os
from math import sin, cos, pi, sqrt

def turn(axis, degrees):
    h = degrees * pi / 360
    return [axis[0] * sin(h), axis[1] * sin(h), axis[2] * sin(h), cos(h)]

# colours: colours on its points in place of a place in a picture: linear red below, green above
def write(path, sides, moves=True, colours=False, keep_uv=False, joint_count=2):
    pos, nor, uv, joint, weight, index = [], [], [], [], [], []
    def quad(points, normal, joints):
        first = len(pos)
        for i, p in enumerate(points):
            pos.append(p); nor.append(normal); uv.append([i & 1, i >> 1])
            joint.append([joints[i], 0, 0, 0]); weight.append([1.0, 0, 0, 0])
        index.extend([first, first + 1, first + 2, first, first + 2, first + 3])
    for i in range(sides):
        a, b = 2 * pi * i / sides, 2 * pi * (i + 1) / sides
        m = (a + b) / 2
        for low, high, j in ((0.0, 0.9, 0), (0.9, 1.8, 1)):
            quad([[0.3 * sin(a), low, 0.3 * cos(a)], [0.3 * sin(b), low, 0.3 * cos(b)],
                  [0.3 * sin(b), high, 0.3 * cos(b)], [0.3 * sin(a), high, 0.3 * cos(a)]], [sin(m), 0, cos(m)], [j] * 4)
    # the arm: forward is +Z
    quad([[-0.05, 1.5, 0.3], [0.05, 1.5, 0.3], [0.05, 1.5, 0.9], [-0.05, 1.5, 0.9]], [0, -1, 0], [1] * 4)
    quad([[-0.05, 1.5, 0.9], [0.05, 1.5, 0.9], [0.05, 1.5, 0.3], [-0.05, 1.5, 0.3]], [0, 1, 0], [1] * 4)
    data, views, accessors = bytearray(), [], []
    def add(rows, kind, code, what):
        while len(data) % 4: data.append(0)
        start = len(data)
        for r in rows:
            data.extend(struct.pack('<%d%s' % (len(r), code), *r))
        views.append(dict(buffer=0, byteOffset=start, byteLength=len(data) - start))
        a = dict(bufferView=len(views) - 1, componentType=what, count=len(rows), type=kind)
        if code == 'f':
            a['min'] = [min(r[i] for r in rows) for i in range(len(rows[0]))]
            a['max'] = [max(r[i] for r in rows) for i in range(len(rows[0]))]
        accessors.append(a)
        return len(accessors) - 1
    if joint_count > 2:
        # Force several skin splits with distinct global joint indices.
        joint = [[i % joint_count, 0, 0, 0] for i in range(len(pos))]
    attributes = dict(POSITION=add(pos, 'VEC3', 'f', 5126), NORMAL=add(nor, 'VEC3', 'f', 5126), TEXCOORD_0=add(uv, 'VEC2', 'f', 5126),
                      JOINTS_0=add(joint, 'VEC4', 'H', 5123) if joint_count > 256 else add(joint, 'VEC4', 'B', 5121), WEIGHTS_0=add(weight, 'VEC4', 'f', 5126))
    indices = add([[i] for i in index], 'SCALAR', 'H', 5123)
    binds = add([[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -0.9, 0, 1]], 'MAT4', 'f', 5126)
    X = [1, 0, 0]
    clips = dict(
        idle=(1, [(0, 0), (0.5, 6), (1, 0)]), walk=(1, [(0, -10), (0.25, 10), (0.5, -10)]),
        attack=(1, [(0, 0), (0.5, 90), (1, 0)]), hit=(1, [(0, 0), (0.125, -20), (0.25, 0)]), death=(0, [(0, 0), (0.5, -90)]))
    animations = []
    for name, (node, keys) in clips.items():
        times = add([[t] for t, _ in keys], 'SCALAR', 'f', 5126)
        turns = add([turn(X, d) for _, d in keys], 'VEC4', 'f', 5126)
        animations.append(dict(name=name, samplers=[dict(input=times, output=turns)], channels=[dict(sampler=0, target=dict(node=node, path='rotation'))]))
    doc = dict(asset=dict(version='2.0'), scene=0, scenes=[dict(nodes=[0, 2])],
        nodes=[dict(name='root', children=[1]), dict(name='top', translation=[0, 0.9, 0]), dict(name='peg', mesh=0, skin=0)],
        meshes=[dict(primitives=[dict(attributes=attributes, indices=indices, material=0)])], materials=[dict(name='peg', doubleSided=False)],
        skins=[dict(joints=[0, 1], inverseBindMatrices=binds)], animations=animations,
        buffers=[dict(byteLength=len(data))], bufferViews=views, accessors=accessors)
    if joint_count > 2:
        extra = list(range(3, joint_count + 1))
        doc['nodes'][0]['children'].extend(extra)
        doc['nodes'].extend(dict(name='joint' + str(i)) for i in extra)
        doc['skins'] = [dict(joints=[0, 1] + extra)]
    if colours:
        if not keep_uv:
            del attributes['TEXCOORD_0']
        attributes['COLOR_0'] = add([[1.0, 0, 0] if j[0] == 0 else [0, 0.2158605, 0] for j in joint], 'VEC3', 'f', 5126)
        doc['buffers'][0]['byteLength'] = len(data)
    if not moves:
        for k in ('skins', 'animations'): del doc[k]
        del doc['nodes'][2]['skin']
        for k in ('JOINTS_0', 'WEIGHTS_0'): del attributes[k]
    head = json.dumps(doc).encode()
    head += b' ' * (-len(head) % 4)
    data.extend(b'\0' * (-len(data) % 4))
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(head) + len(data)))
        f.write(struct.pack('<I4s', len(head), b'JSON') + head)
        f.write(struct.pack('<I4s', len(data), b'BIN\0') + data)

for suffix, sides in (('', 12), ('.mid', 6), ('.far', 4)):
    write(os.path.join(sys.argv[1], 'peg' + suffix + '.glb'), sides)
write(os.path.join(sys.argv[1], 'post.glb'), 4, False)
write(os.path.join(sys.argv[1], 'painted.glb'), 12, colours=True)
write(os.path.join(sys.argv[1], 'paint-uv.glb'), 12, colours=True, keep_uv=True)
write(os.path.join(sys.argv[1], 'too-many-joints.glb'), 33, joint_count=257)
