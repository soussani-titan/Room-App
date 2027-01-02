extension HomePage {
    /// The page, with `{{NAMES}}` where the home goes. Written by hand without libraries, so there is
    /// nothing to update and no licence to carry along. `scripts/check-page.mjs` opens it in a browser.
    static let template = #"""
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src blob:">
        <meta name="robots" content="noindex">
        <title>{{TITLE}}</title>
        <style>
        :root { --paper: #e9edf1; --ink: #1d2730; --soft: #5b6874; --panel: #ffffffe8; --line: #cfd7de; --accent: #0b64c0; }
        * { box-sizing: border-box; }
        body { margin: 0; font: 16px/1.4 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; color: var(--ink); background: var(--paper); }
        h1 { font-size: 1.05rem; margin: 0; font-weight: 650; }
        header { padding: 1rem; }
        figure { margin: 1rem; text-align: center; }
        figcaption { font-weight: 600; margin: .5rem; }
        figure svg { max-width: 100%; height: auto; background: #fff; border-radius: 12px; }
        #note { color: var(--soft); margin: .25rem 0 0; }
        canvas, #labels, #bar, #tools, #levels, #hint, #card, #stick, #line { display: none; }
        .live { height: 100dvh; overflow: hidden; touch-action: none; }
        .live #note { display: none; }
        .live header { position: fixed; z-index: 3; left: 0; right: 0; top: 0; display: flex; gap: .75rem; align-items: center; padding: calc(.75rem + env(safe-area-inset-top)) 1rem .75rem; pointer-events: none; }
        .live h1 { text-shadow: 0 0 4px #fff, 0 0 10px #fff, 0 0 2px #fff; flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        .live #bar, .live #tools, .live #levels { display: flex; gap: 2px; background: var(--panel); border-radius: 12px; padding: 3px; box-shadow: 0 1px 6px #0002; pointer-events: auto; }
        .live #tools, .live #levels { position: fixed; z-index: 3; bottom: calc(1rem + env(safe-area-inset-bottom)); }
        .live #tools { right: 1rem; }
        .live #levels { left: 1rem; flex-direction: column-reverse; }
        .live #levels:empty { display: none; }
        button { font: inherit; font-size: .92rem; color: inherit; background: none; border: 0; border-radius: 9px; padding: .5rem .8rem; min-height: 40px; cursor: pointer; }
        button:hover { background: #0000000d; }
        button[aria-pressed=true] { background: var(--accent); color: #fff; }
        button:focus-visible { outline: 3px solid var(--accent); outline-offset: 1px; }
        .live canvas { display: block; position: fixed; inset: 0; width: 100%; height: 100%; outline: none; cursor: grab; }
        .live #labels, .live #line { display: block; position: fixed; inset: 0; width: 100%; height: 100%; pointer-events: none; overflow: hidden; }
        #labels button { position: absolute; left: 0; top: 0; pointer-events: auto; background: var(--panel); padding: .2rem .6rem; min-height: 0; line-height: 1.2; white-space: nowrap; box-shadow: 0 1px 4px #0002; }
        #labels small { display: block; color: var(--soft); }
        .live #hint, .live #card { position: fixed; z-index: 2; left: 50%; transform: translateX(-50%); background: var(--panel); border-radius: 12px; padding: .5rem .9rem; box-shadow: 0 1px 6px #0002; max-width: min(30rem, calc(100vw - 2rem)); text-align: center; }
        .live #hint { display: block; top: calc(4.5rem + env(safe-area-inset-top)); color: var(--soft); font-size: .92rem; transition: opacity .6s; pointer-events: none; }
        #hint.gone { opacity: 0; }
        .live #card:not(:empty) { display: block; bottom: calc(5.2rem + env(safe-area-inset-bottom)); }
        #card b { display: block; }
        .live #stick { position: fixed; z-index: 3; left: 50%; bottom: calc(1rem + env(safe-area-inset-bottom)); margin-left: -52px; width: 104px; height: 104px; border-radius: 50%; background: #ffffff66; border: 2px solid #ffffffb0; touch-action: none; }
        #stick i { position: absolute; left: 50%; top: 50%; width: 46px; height: 46px; margin: -23px; border-radius: 50%; background: var(--panel); box-shadow: 0 1px 6px #0003; }
        #plans { max-width: 1100px; margin: 0 auto; }
        .live #plans { display: none; }
        .live.plan #plans { display: block; position: fixed; inset: 0; max-width: none; background: #fff; overflow: hidden; cursor: grab; }
        .live.plan figure { position: absolute; inset: 4.5rem 1rem 5rem; margin: 0; display: none; }
        .live.plan figure.on { display: block; }
        .live.plan figcaption { display: none; }
        .live.plan figure svg { width: 100%; height: 100%; transform-origin: 0 0; border-radius: 0; }
        .plan #tools, .plan canvas, .plan #labels, .plan #line, .plan #stick, .plan #card, .plan #hint { display: none !important; }
        #line text { font: 600 15px system-ui, sans-serif; fill: var(--ink); stroke: #fff; stroke-width: 4px; paint-order: stroke; text-anchor: middle; }
        @media (max-width: 640px) { .live header { flex-wrap: wrap; } .live h1 { flex-basis: 100%; text-align: center; } .live #bar { margin: 0 auto; } .live #hint { top: calc(7.2rem + env(safe-area-inset-top)); } .walk #levels { bottom: calc(8.5rem + env(safe-area-inset-bottom)); } .walk.touch #tools { bottom: calc(8.5rem + env(safe-area-inset-bottom)); } .walk.touch #card:not(:empty) { bottom: calc(12.5rem + env(safe-area-inset-bottom)); } .live.plan figure { top: 7rem; } }
        @media (prefers-reduced-motion: reduce) { .live #hint { transition: none; } }
        @media print { .live #plans, .live.plan #plans { display: block; position: static; } .live { height: auto; overflow: visible; } .live.plan figure { display: block; position: static; } header, canvas, #labels, #line, #tools, #levels, #hint, #card, #stick { display: none !important; } }
        </style>
        </head>
        <body>
        <header>
        <h1>{{TITLE}}</h1>
        <p id="note">Open this file in a browser on a computer to turn the home and walk through it in 3D.</p>
        <nav id="bar"></nav>
        </header>
        <canvas tabindex="0" aria-label="3D view of the home"></canvas>
        <svg id="line" aria-hidden="true"></svg>
        <div id="labels"></div>
        <div id="hint" role="status"></div>
        <div id="card" role="status"></div>
        <div id="levels"></div>
        <div id="tools"></div>
        <div id="stick" aria-hidden="true"><i></i></div>
        <main id="plans">
        {{PLANS}}
        </main>
        <script type="application/json" id="scene">{{SCENE}}</script>
        <script type="text/plain" id="bytes">{{BYTES}}</script>
        <script>
        "use strict";
        (async () => {
        const words = {
          overview: "3D", walk: "Walk", plan: "Plans", measure: "Measure", furniture: "Furniture",
          turnHint: "Drag to turn, scroll to zoom. Click a room to walk in.",
          turnTouchHint: "Drag to turn, pinch to zoom. Tap a room to walk in.",
          walkHint: "Drag to look around. Click the floor to go there, or use the arrow keys.",
          stickHint: "Drag to look around. Tap the floor or use the stick to walk.",
          measureHint: "Choose two points to measure between them.",
          noGraphics: "This browser cannot show 3D. Here are the plans.",
        };
        const find = id => document.getElementById(id);
        const body = document.body, canvas = document.querySelector("canvas");
        const gl = canvas.getContext("webgl2", { antialias: true, alpha: false, powerPreference: "high-performance" });
        if (!gl) { find("note").textContent = words.noGraphics; return; }

        // MARK: Reading

        const scene = JSON.parse(find("scene").textContent);
        const text = atob(find("bytes").textContent);
        const bytes = new Uint8Array(text.length);
        for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i);

        // The compression of zip files, RFC 1951. Browsers from before 2023 have none of their own.
        function inflate(data, size) {
          const out = new Uint8Array(size);
          let at = 0, end = 0, hold = 0, held = 0;
          const bits = count => {
            while (held < count) { hold |= data[at++] << held; held += 8; }
            const value = hold & ((1 << count) - 1);
            hold >>>= count; held -= count;
            return value;
          };
          const tree = lengths => {
            const counts = new Uint16Array(16), starts = new Uint16Array(16), symbols = new Uint16Array(lengths.length);
            for (const length of lengths) counts[length]++;
            counts[0] = 0;
            for (let i = 1; i < 16; i++) starts[i] = starts[i - 1] + counts[i - 1];
            lengths.forEach((length, symbol) => { if (length) symbols[starts[length]++] = symbol; });
            return { counts, symbols };
          };
          const read = ({ counts, symbols }) => {
            let code = 0, first = 0, index = 0;
            for (let length = 1; length < 16; length++) {
              code |= bits(1);
              const count = counts[length];
              if (code - count < first) return symbols[index + code - first];
              index += count; first = (first + count) << 1; code <<= 1;
            }
            throw new Error("damaged file");
          };
          const lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
          const lengthBits = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
          for (let isLast = 0; !isLast;) {
            isLast = bits(1);
            const kind = bits(2);
            let literals, distances;
            if (kind === 0) {
              hold = held = 0;
              const count = data[at] | data[at + 1] << 8;
              out.set(data.subarray(at + 4, at + 4 + count), end);
              at += 4 + count; end += count;
              continue;
            } else if (kind === 1) {
              literals = tree(Array.from({ length: 288 }, (_, i) => i < 144 ? 8 : i < 256 ? 9 : i < 280 ? 7 : 8));
              distances = tree(new Array(30).fill(5));
            } else {
              const counts = [bits(5) + 257, bits(5) + 1, bits(4) + 4], order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
              const small = new Array(19).fill(0);
              for (let i = 0; i < counts[2]; i++) small[order[i]] = bits(3);
              const codes = tree(small), lengths = [];
              while (lengths.length < counts[0] + counts[1]) {
                const symbol = read(codes);
                if (symbol < 16) { lengths.push(symbol); continue; }
                const value = symbol === 16 ? lengths[lengths.length - 1] : 0;
                const times = symbol === 16 ? 3 + bits(2) : symbol === 17 ? 3 + bits(3) : 11 + bits(7);
                for (let i = 0; i < times; i++) lengths.push(value);
              }
              literals = tree(lengths.slice(0, counts[0]));
              distances = tree(lengths.slice(counts[0]));
            }
            for (;;) {
              const symbol = read(literals);
              if (symbol < 256) { out[end++] = symbol; continue; }
              if (symbol === 256) break;
              const length = lengthBase[symbol - 257] + bits(lengthBits[symbol - 257]);
              const code = read(distances), more = code < 4 ? 0 : (code >> 1) - 1;
              const distance = (code < 4 ? code : (2 + (code & 1)) << more) + 1 + bits(more);
              for (let i = 0; i < length; i++, end++) out[end] = out[end - distance];
            }
          }
          return out;
        }

        // MARK: Shaders

        function program(vertex, fragment) {
          const result = gl.createProgram();
          for (const [kind, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
            const shader = gl.createShader(kind);
            gl.shaderSource(shader, "#version 300 es\nprecision highp float;\nprecision highp sampler2DShadow;\n" + source);
            gl.compileShader(shader);
            if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(shader));
            gl.attachShader(result, shader);
          }
          gl.linkProgram(result);
          const names = {};
          const count = gl.getProgramParameter(result, gl.ACTIVE_UNIFORMS);
          for (let i = 0; i < count; i++) { const { name } = gl.getActiveUniform(result, i); names[name] = gl.getUniformLocation(result, name); }
          return { result, names };
        }
        const placing = `
        layout(location = 0) in vec3 corner;
        layout(location = 1) in vec3 facing;
        layout(location = 2) in vec2 spot;
        uniform mat4 view;
        uniform vec4 place, box;
        vec3 turned(vec3 v) { float c = cos(place.w), s = sin(place.w); return vec3(c * v.x + s * v.z, v.y, c * v.z - s * v.x); }
        vec3 where() { return turned(corner * box.w + box.xyz) + place.xyz; }
        `;
        const lit = program(placing + `
        out vec3 world, normal; out vec2 uv;
        void main() { world = where(); normal = turned(facing); uv = spot; gl_Position = view * vec4(world, 1); }`, `
        in vec3 world, normal; in vec2 uv;
        uniform mat4 sunView;
        uniform vec3 eye, sun;
        uniform vec4 color, surface;  // roughness, metal, glow, picture
        uniform vec3 light;  // sun, sky, chosen
        uniform vec3 paper;  // behind everything
        uniform vec3 below;  // the light from the floor
        uniform float floorSize;
        uniform sampler2D picture;
        uniform sampler2DShadow shade;
        out vec4 result;
        float sunlight(vec3 at) {
          vec3 p = (sunView * vec4(at, 1)).xyz * .5 + .5;
          if (any(lessThan(p, vec3(0))) || any(greaterThan(p, vec3(1)))) return 1.;
          float sum = 0.;
          for (int x = -1; x < 2; x++) for (int y = -1; y < 2; y++) sum += texture(shade, vec3(p.xy + vec2(x, y) / 1600., p.z));
          return sum / 9.;
        }
        vec3 sky(float up) { return mix(below, vec3(.93, .97, 1.), smoothstep(-.7, .8, up)); }
        void main() {
          if (floorSize > 0.) {  // The ground around the home only shows its shadow.
            float far = clamp(length(world.xz) / floorSize, 0., 1.);
            result = vec4(paper * mix(.80, 1., max(sunlight(world), smoothstep(.5, 1., far))), 1);
            return;
          }
          vec3 N = normalize(gl_FrontFacing ? normal : -normal), V = normalize(eye - world);
          vec3 base = surface.w > 0. ? texture(picture, uv).rgb : color.rgb;
          float rough = max(surface.x, .08), metal = surface.y, straight = max(dot(N, sun), 0.);
          float shine = straight > 0. ? sunlight(world + N * .015) * straight * light.x : 0.;
          vec3 mirrored = mix(vec3(.04), base, metal), H = normalize(V + sun);
          float edge = pow(1. - max(dot(N, V), 0.), 5.);
          vec3 fresnel = mirrored + (max(vec3(1. - rough), mirrored) - mirrored) * edge;
          vec3 around = sky(N.y) * light.y * (1. + .16 * dot(N, vec3(.7, 0, .45)));
          vec3 sum = base * (1. - metal) * (around + shine * vec3(1., .96, .9));
          sum += fresnel * sky(reflect(-V, N).y) * light.y * (1. - .75 * rough);
          float a = rough * rough, d = max(dot(N, H), 0.), q = d * d * (a * a - 1.) + 1.;
          sum += mirrored * shine * min(a * a / (q * q) * .25, 6.);
          sum = mix(sum, base * 1.6, surface.z);
          sum = mix(sum, vec3(.05, .35, .85), light.z);
          sum = sum * (1. + sum * .12) / (1. + sum * .28);
          result = vec4(pow(clamp(sum, 0., 1.), vec3(1. / 2.2)), color.a + (1. - color.a) * edge * .6);
        }`);
        const flat = program(placing + "void main() { gl_Position = view * vec4(where(), 1); }", "void main() {}");

        // MARK: Shapes

        const shapes = inflate(bytes.subarray(0, scene.shapes[0]), scene.shapes[1]);
        let offset = 0;
        const meshes = scene.meshes.map(([corners, count, hasPicture, x, y, z, reach]) => {
          const stride = hasPicture ? 20 : 12, isSmall = corners <= 65536;
          const array = gl.createVertexArray(), start = offset;
          gl.bindVertexArray(array);
          gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
          gl.bufferData(gl.ARRAY_BUFFER, shapes.subarray(offset, offset += corners * stride), gl.STATIC_DRAW);
          gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, gl.SHORT, true, stride, 0);
          gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 3, gl.BYTE, true, stride, 8);
          if (hasPicture) { gl.enableVertexAttribArray(2); gl.vertexAttribPointer(2, 2, gl.FLOAT, false, stride, 12); }
          const size = (isSmall ? count + count % 2 : count * 2) * 2;
          const indices = isSmall ? new Uint16Array(shapes.buffer, offset, count) : new Uint32Array(shapes.buffer, offset, count);
          offset += size;
          gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
          gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indices, gl.STATIC_DRAW);
          // For touches: corners in metres.
          const source = new DataView(shapes.buffer, start), points = new Float32Array(corners * 3);
          for (let i = 0; i < corners; i++) for (let axis = 0; axis < 3; axis++)
            points[i * 3 + axis] = source.getInt16(i * stride + axis * 2, true) / 32767 * reach + [x, y, z][axis];
          return { array, count, kind: isSmall ? gl.UNSIGNED_SHORT : gl.UNSIGNED_INT, box: [x, y, z, reach], indices, points };
        });
        gl.bindVertexArray(null);

        let from = scene.shapes[0];
        const pictures = await Promise.all(scene.pictures.map(async size => {
          const image = await createImageBitmap(new Blob([bytes.subarray(from, from += size)], { type: "image/png" }));
          const texture = gl.createTexture(), sharp = gl.getExtension("EXT_texture_filter_anisotropic");
          gl.bindTexture(gl.TEXTURE_2D, texture);
          gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, image);
          gl.generateMipmap(gl.TEXTURE_2D);
          gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
          if (sharp) gl.texParameterf(gl.TEXTURE_2D, sharp.TEXTURE_MAX_ANISOTROPY_EXT, 8);
          return texture;
        }));
        const nothing = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, nothing);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));

        const shadowSize = Math.min(2048, gl.getParameter(gl.MAX_TEXTURE_SIZE));
        const shadow = gl.createTexture(), shadowTarget = gl.createFramebuffer();
        gl.bindTexture(gl.TEXTURE_2D, shadow);
        gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, shadowSize, shadowSize);
        for (const [name, value] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]])
          gl.texParameteri(gl.TEXTURE_2D, name, value);
        gl.bindFramebuffer(gl.FRAMEBUFFER, shadowTarget);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, shadow, 0);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);

        // A square metre of ground, made larger when drawn.
        const ground = gl.createVertexArray();
        gl.bindVertexArray(ground);
        gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
        gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, 0, -1, -1, 0, 1, 1, 0, -1, 1, 0, 1]), gl.STATIC_DRAW);
        gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);
        gl.bindVertexArray(null);

        // MARK: Vectors

        const add = (a, b, by = 1) => a.map((value, i) => value + b[i] * by);
        const dot = (a, b) => a.reduce((sum, value, i) => sum + value * b[i], 0);
        const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
        const unit = a => a.map(value => value / (Math.hypot(...a) || 1));
        const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
        function times(a, b) {
          const result = new Float32Array(16);
          for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) for (let k = 0; k < 4; k++) result[i * 4 + j] += a[k * 4 + j] * b[i * 4 + k];
          return result;
        }
        function looking(eye, ahead, up = [0, 1, 0]) {
          const back = ahead.map(value => -value), right = unit(cross(up, back)), top = cross(back, right);
          const matrix = new Float32Array([right[0], top[0], back[0], 0, right[1], top[1], back[1], 0, right[2], top[2], back[2], 0, -dot(right, eye), -dot(top, eye), -dot(back, eye), 1]);
          return { matrix, right, top };
        }
        function perspective(tangent, aspect, near, far) {
          return [1 / (tangent * aspect), 0, 0, 0, 0, 1 / tangent, 0, 0, 0, 0, (far + near) / (near - far), -1, 0, 0, 2 * far * near / (near - far), 0];
        }

        // MARK: State

        const nodes = scene.nodes.map(node => {
          let low = [1e9, 1e9, 1e9], high = [-1e9, -1e9, -1e9];
          const c = Math.cos(node.turn), s = Math.sin(node.turn);
          for (const [mesh] of node.pieces) {
            const { points } = meshes[mesh];
            for (let i = 0; i < points.length; i += 3) {
              const [x, y, z] = [points[i], points[i + 1], points[i + 2]];
              const point = [c * x + s * z + node.at[0], y + node.at[1], c * z - s * x + node.at[2]];
              for (let axis = 0; axis < 3; axis++) { low[axis] = Math.min(low[axis], point[axis]); high[axis] = Math.max(high[axis], point[axis]); }
            }
          }
          return { ...node, low, high, isSeen: true };
        });
        const floors = scene.floors;
        // What stays, so that going from floor to floor doesn't move the home.
        const solid = nodes.filter(node => node.kind === "Walls" || node.kind === "Floors");
        const low = [0, 1, 2].map(axis => Math.min(...(solid.length ? solid : nodes).map(node => node.low[axis]), 1e6)).map(value => value === 1e6 ? -2 : value);
        const high = [0, 1, 2].map(axis => Math.max(...(solid.length ? solid : nodes).map(node => node.high[axis]), -1e6)).map(value => value === -1e6 ? 2 : value);
        const radius = Math.max(Math.hypot(...add(high, low, -1)) / 2, 1.5);
        const sun = unit([.45, 1, .62]);
        const orbit = { target: [(low[0] + high[0]) / 2, 0, (low[2] + high[2]) / 2], turn: Math.PI / 5, rise: .9, distance: 10 };
        const walker = { at: [0, 0], heading: 0, pitch: 0, goal: null, stuck: 0, height: 1.65, feet: 0 };
        const keys = new Set();
        let mode = "", level = 0, hasFurniture = true, isMeasuring = false, points = [], chosen = null;
        let camera = null, needsPicture = true, needsShadow = true, stick = [0, 0], last = 0, seen = "";
        const isTouch = matchMedia("(pointer: coarse)").matches;

        const isWalking = () => mode === "walk";
        function frame() {
          orbit.target = [(low[0] + high[0]) / 2, floors[level]?.base ?? 0, (low[2] + high[2]) / 2];
          const narrow = Math.atan(Math.tan(Math.PI * 25 / 180) * Math.min(innerWidth / innerHeight, 1));
          const size = Math.hypot(high[0] - low[0], high[2] - low[2], 2.6) / 2;
          orbit.distance = size / Math.sin(narrow) * 1.02;
        }
        const largest = () => [...(floors[level]?.rooms ?? [])].sort((a, b) => b.size - a.size)[0];
        function stand(room) {
          if (room) Object.assign(walker, { at: [...room.start], heading: room.heading, pitch: -.05, goal: null, feet: room.base, isPlaced: true });
        }
        function enter(room) {
          level = Math.max(floors.findIndex(floor => floor.rooms.includes(room)), 0);
          stand(room);
          choose("walk");
        }
        function choose(next) {
          if (next === "walk" && !walker.isPlaced) stand(largest());
          mode = next;
          chosen = null;
          if (mode === "plan") isMeasuring = false;
          refresh();
          hint(isMeasuring ? words.measureHint : mode === "walk" ? (isTouch ? words.stickHint : words.walkHint) : isTouch ? words.turnTouchHint : words.turnHint);
        }
        function go(to) {
          if (level === to) return;
          level = to;
          points = []; chosen = null;
          stand(largest());
          orbit.target[1] = floors[level].base;
          refresh();
        }
        function inside([x, y], outline) {
          let result = false;
          for (let i = 0, j = outline.length - 1; i < outline.length; j = i++) {
            const [a, b] = [outline[i], outline[j]];
            if (a[1] > y !== b[1] > y && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) result = !result;
          }
          return result;
        }
        let hintTimer = 0;
        function hint(message) {
          const place = find("hint");
          place.textContent = message;
          place.classList.remove("gone");
          clearTimeout(hintTimer);
          hintTimer = setTimeout(() => place.classList.add("gone"), 7000);
        }
        function button(title, isOn, action) {
          const result = document.createElement("button");
          result.type = "button";
          result.textContent = title;
          if (isOn !== null) result.setAttribute("aria-pressed", isOn);
          result.onclick = action;
          return result;
        }
        function refresh() {
          body.className = ["live", mode, isTouch ? "touch" : ""].join(" ").trim();
          find("bar").replaceChildren(...["overview", "walk", "plan"].map(name => button(words[name], mode === name, () => choose(name))));
          find("levels").replaceChildren(...(floors.length > 1 ? floors.map((floor, i) => button(floor.name, level === i, () => go(i))) : []));
          const tools = [button(words.measure, isMeasuring, () => {
            isMeasuring = !isMeasuring; points = []; chosen = null;
            refresh();
            if (isMeasuring) hint(words.measureHint);
          })];
          if (nodes.some(node => node.kind === "Furniture")) tools.push(button(words.furniture, hasFurniture, () => { hasFurniture = !hasFurniture; chosen = null; refresh(); }));
          find("tools").replaceChildren(...tools);
          find("stick").style.display = isWalking() && isTouch ? "block" : "none";
          const card = find("card");
          card.replaceChildren();
          if (chosen) {
            const name = document.createElement("b");
            name.textContent = chosen.name;
            card.append(name, chosen.size);
          }
          find("labels").replaceChildren(...(mode === "overview" && !isMeasuring ? labels() : []));
          document.querySelectorAll("figure").forEach((figure, i) => figure.classList.toggle("on", i === level));
          planView = { x: 0, y: 0, scale: 1 };
          movePlan();
          seen = "";
          draw();
        }
        function labels() {
          // The larger ones first, as they keep their names when there isn't room for all.
          return [...(floors[level]?.rooms ?? [])].sort((a, b) => b.size - a.size).map(room => {
            const result = button(room.name, null, () => enter(room)), area = document.createElement("small");
            area.textContent = room.area;
            result.append(area);
            result.place = [room.middle[0], room.base + .1, room.middle[1]];
            return result;
          });
        }

        // MARK: Drawing

        function draw() { if (!needsPicture) { needsPicture = true; requestAnimationFrame(tick); } }

        function look() {
          const aspect = innerWidth / innerHeight;
          if (isWalking()) {
            const ahead = [Math.sin(walker.heading) * Math.cos(walker.pitch), Math.sin(walker.pitch), -Math.cos(walker.heading) * Math.cos(walker.pitch)];
            // On an upright screen, the wider angle is the height.
            const tangent = Math.tan(Math.PI * (aspect < 1 ? 37 : 30) / 180);
            return { eye: [walker.at[0], walker.feet + walker.height, walker.at[1]], ahead, tangent, aspect, near: .05, far: radius * 2 + 60 };
          }
          const flat = Math.cos(orbit.rise), toward = [Math.sin(orbit.turn) * flat, Math.sin(orbit.rise), Math.cos(orbit.turn) * flat];
          return { eye: add(orbit.target, toward, orbit.distance), ahead: toward.map(value => -value), tangent: Math.tan(Math.PI * 25 / 180), aspect, near: Math.max(orbit.distance / 100, .05), far: orbit.distance + radius * 8 };
        }
        function isVisible(node) {
          if (!hasFurniture && node.kind === "Furniture") return false;
          if (isWalking()) return true;
          if (node.floor > level || node.kind === "Ceilings") return false;
          const toward = [Math.sin(orbit.turn), Math.cos(orbit.turn)];
          return !node.outward || dot(node.outward, toward) <= .1;
        }
        function drawNode({ names }, node, each) {
          gl.uniform4f(names.place, ...node.at, node.turn);
          for (const [mesh, number] of node.pieces) {
            const shape = meshes[mesh];
            if (!each(scene.looks[number])) continue;
            gl.uniform4fv(names.box, shape.box);
            gl.bindVertexArray(shape.array);
            gl.drawElements(gl.TRIANGLES, shape.count, shape.kind, 0);
          }
        }
        let sunView = new Float32Array(16);
        function drawShadow() {
          const middle = low.map((value, axis) => (value + high[axis]) / 2), reach = radius * 1.15;
          const { matrix } = looking(add(middle, sun, reach), sun.map(value => -value));
          sunView = times([1 / reach, 0, 0, 0, 0, 1 / reach, 0, 0, 0, 0, -1 / reach, 0, 0, 0, -1, 1], matrix);
          gl.bindFramebuffer(gl.FRAMEBUFFER, shadowTarget);
          gl.viewport(0, 0, shadowSize, shadowSize);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.enable(gl.POLYGON_OFFSET_FILL);
          gl.polygonOffset(2, 4);
          gl.useProgram(flat.result);
          gl.uniformMatrix4fv(flat.names.view, false, sunView);
          for (const node of nodes) if (node.isSeen && node.kind !== "Ceilings") drawNode(flat, node, ({ color, surface }) => color[3] === 1 && !surface[2]);
          gl.disable(gl.POLYGON_OFFSET_FILL);
          gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        }
        function picture() {
          const ratio = Math.min(devicePixelRatio || 1, 2), width = Math.round(innerWidth * ratio), height = Math.round(innerHeight * ratio);
          if (canvas.width !== width || canvas.height !== height) { canvas.width = width; canvas.height = height; }
          let now = "";
          for (const node of nodes) { node.isSeen = isVisible(node); now += node.isSeen ? 1 : 0; }
          gl.enable(gl.DEPTH_TEST);
          if (now !== seen) { seen = now; drawShadow(); }

          const view = look(), { eye, ahead } = view, { matrix, right, top } = looking(eye, ahead);
          camera = { ...view, right, top, matrix: times(perspective(view.tangent, view.aspect, view.near, view.far), matrix) };
          const paper = isWalking() ? [.80, .88, .95] : [.914, .929, .945];
          gl.viewport(0, 0, width, height);
          gl.clearColor(...paper, 1);
          gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
          const { names } = lit;
          gl.useProgram(lit.result);
          gl.uniformMatrix4fv(names.view, false, camera.matrix);
          gl.uniformMatrix4fv(names.sunView, false, sunView);
          gl.uniform3fv(names.eye, eye);
          gl.uniform3fv(names.sun, sun);
          gl.uniform3fv(names.paper, isWalking() ? [.78, .82, .78] : paper);
          gl.uniform1i(names.picture, 0);
          gl.uniform1i(names.shade, 1);
          gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, shadow);
          gl.activeTexture(gl.TEXTURE0);
          // Outdoors the sun, indoors more of what comes from walls and lamps.
          const light = isWalking() ? [.25, 1.08] : [.62, .72];
          gl.uniform3fv(names.below, isWalking() ? [.90, .87, .83] : [.50, .46, .41]);
          const size = radius * 5;
          gl.uniform4f(names.place, 0, low[1] - .02, 0, 0);
          gl.uniform4f(names.box, 0, 0, 0, size);
          gl.uniform1f(names.floorSize, size);
          gl.bindVertexArray(ground);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          gl.uniform1f(names.floorSize, 0);
          const pass = isClear => {
            for (const node of nodes) {
              if (!node.isSeen) continue;
              gl.uniform3f(names.light, ...light, node === chosen ? .3 : 0);
              drawNode(lit, node, ({ color, surface, picture }) => {
                if (color[3] < 1 !== isClear) return false;
                gl.uniform4fv(names.color, color);
                gl.uniform4f(names.surface, ...surface, picture === undefined ? 0 : 1);
                gl.bindTexture(gl.TEXTURE_2D, picture === undefined ? nothing : pictures[picture]);
                return true;
              });
            }
          };
          pass(false);
          gl.enable(gl.BLEND);
          gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
          gl.depthMask(false);
          pass(true);
          gl.depthMask(true);
          gl.disable(gl.BLEND);
          overlay();
        }
        /// Nil behind the camera.
        function project([x, y, z]) {
          const m = camera.matrix, w = m[3] * x + m[7] * y + m[11] * z + m[15];
          if (w < camera.near) return null;
          return [((m[0] * x + m[4] * y + m[8] * z + m[12]) / w + 1) / 2 * innerWidth, (1 - (m[1] * x + m[5] * y + m[9] * z + m[13]) / w) / 2 * innerHeight];
        }
        function overlay() {
          const taken = [];
          for (const label of find("labels").children) {
            const at = project(label.place);
            const box = at && [at[0] - label.offsetWidth / 2, at[1] - label.offsetHeight / 2, at[0] + label.offsetWidth / 2, at[1] + label.offsetHeight / 2];
            const isFree = box && !taken.some(other => box[0] < other[2] && box[2] > other[0] && box[1] < other[3] && box[3] > other[1]);
            label.style.visibility = isFree ? "visible" : "hidden";
            if (isFree) { taken.push(box); label.style.transform = `translate(${box[0]}px, ${box[1]}px)`; }
          }
          const ends = points.map(project);
          let drawing = "";
          for (const end of ends) if (end) drawing += `<circle cx="${end[0]}" cy="${end[1]}" r="6" fill="#0b64c0" stroke="#fff" stroke-width="2"/>`;
          if (ends[0] && ends[1]) {
            const [a, b] = ends;
            drawing = `<path d="M${a} L${b}" stroke="#fff" stroke-width="6"/><path d="M${a} L${b}" stroke="#0b64c0" stroke-width="3"/>` + drawing
              + `<text x="${(a[0] + b[0]) / 2}" y="${(a[1] + b[1]) / 2 - 10}">${length(Math.hypot(...add(points[0], points[1], -1)))}</text>`;
          }
          find("line").innerHTML = drawing;
        }
        function length(metres) {
          if (scene.units === "metric") return metres.toFixed(2) + " m";
          const inches = Math.round(metres / .0254);
          return `${Math.floor(inches / 12)}′ ${inches % 12}″`;
        }

        // MARK: Walking

        function push() {
          const clearance = .2, walls = floors[level].walls;
          for (let round = 0; round < 4; round++) {
            let isFree = true;
            for (const [ax, ay, bx, by, half] of walls) {
              const size = Math.hypot(bx - ax, by - ay);
              if (!size) continue;
              const along = [(bx - ax) / size, (by - ay) / size], across = [-along[1], along[0]], way = [walker.at[0] - ax, walker.at[1] - ay];
              const [u, v] = [dot(way, along), dot(way, across)], offset = [u - clamp(u, 0, size), v - clamp(v, -half, half)], distance = Math.hypot(...offset);
              if (distance >= clearance - 1e-9) continue;
              isFree = false;
              const out = distance > 1e-9 ? offset.map(value => value * (clearance - distance) / distance) : [0, (v < 0 ? -1 : 1) * (half + clearance) - v];
              walker.at = [walker.at[0] + along[0] * out[0] + across[0] * out[1], walker.at[1] + along[1] * out[0] + across[1] * out[1]];
            }
            if (isFree) return;
          }
        }
        const pressed = (...names) => names.some(name => keys.has(name)) ? 1 : 0;
        function walk(seconds) {
          const turn = pressed("ArrowRight") - pressed("ArrowLeft");
          walker.heading += turn * 1.8 * seconds;
          let [side, ahead] = [pressed("KeyD") - pressed("KeyA") + stick[0], pressed("KeyW", "ArrowUp") - pressed("KeyS", "ArrowDown") + stick[1]];
          let way = [Math.sin(walker.heading) * ahead + Math.cos(walker.heading) * side, Math.sin(walker.heading) * side - Math.cos(walker.heading) * ahead];
          let speed = Math.min(Math.hypot(...way), 1) * 1.9;
          if (speed) walker.goal = null;
          if (walker.goal) {
            way = add(walker.goal, walker.at, -1);
            const left = Math.hypot(...way);
            speed = Math.min(2.6, left / .2);
            if (left < .03) { walker.goal = null; return turn !== 0; }
          }
          if (!speed) return turn !== 0;
          const before = walker.at, [x, y] = unit(way), steps = Math.max(Math.ceil(speed * seconds / .04), 1);
          for (let i = 0; i < steps; i++) { walker.at = add(walker.at, [x, y], speed * seconds / steps); push(); }
          walker.at = walker.at.map((value, axis) => clamp(value, low[axis * 2] - 5, high[axis * 2] + 5));
          const room = floors[level].rooms.find(room => inside(walker.at, room.outline));
          walker.feet = room ? room.base : floors[level].base;
          // A wall is in the way.
          if (walker.goal && Math.hypot(...add(walker.at, before, -1)) < speed * seconds * .2 && ++walker.stuck > 8) { walker.goal = null; walker.stuck = 0; }
          return true;
        }
        function tick(time) {
          const seconds = clamp((time - last) / 1000, 0, .1);
          last = time;
          needsPicture = isWalking() && walk(seconds);
          if (mode !== "plan") picture();
          if (needsPicture) requestAnimationFrame(tick);
        }

        // MARK: Touches

        function ray(x, y) {
          const u = (x / innerWidth * 2 - 1) * camera.tangent * camera.aspect, v = (1 - y / innerHeight * 2) * camera.tangent;
          return unit(add(add(camera.ahead, camera.right, u), camera.top, v));
        }
        function hit(x, y) {
          const direction = ray(x, y), eye = camera.eye;
          let best = null;
          for (const node of nodes) {
            if (!node.isSeen) continue;
            let near = 0, far = best?.distance ?? 1e9;
            for (let axis = 0; axis < 3; axis++) {
              const one = (node.low[axis] - 1e-3 - eye[axis]) / direction[axis], other = (node.high[axis] + 1e-3 - eye[axis]) / direction[axis];
              near = Math.max(near, Math.min(one, other)); far = Math.min(far, Math.max(one, other));
            }
            if (!(near <= far)) continue;
            const c = Math.cos(node.turn), s = Math.sin(node.turn), local = ([x, y, z]) => [c * x - s * z, y, s * x + c * z];
            const o = local(add(eye, node.at, -1)), d = local(direction);
            for (const [mesh, number] of node.pieces) {
              if (node.kind === "Doors and Windows" && scene.looks[number].color[3] < 1) continue;
              const { indices, points } = meshes[mesh];
              for (let i = 0; i < indices.length; i += 3) {
                const corner = n => { const at = indices[i + n] * 3; return [points[at], points[at + 1], points[at + 2]]; };
                const a = corner(0), e = add(corner(1), a, -1), f = add(corner(2), a, -1), p = cross(d, f), determinant = dot(e, p);
                if (Math.abs(determinant) < 1e-12) continue;
                const t = add(o, a, -1), u = dot(t, p) / determinant;
                if (u < 0 || u > 1) continue;
                const q = cross(t, e), v = dot(d, q) / determinant, distance = dot(f, q) / determinant;
                if (v < 0 || u + v > 1 || distance < 1e-3 || distance >= (best?.distance ?? 1e9)) continue;
                best = { distance, node };
              }
            }
          }
          return best && { ...best, point: add(eye, direction, best.distance) };
        }
        function tap(x, y) {
          const found = hit(x, y);
          if (isMeasuring) {
            if (found) points = points.length === 1 ? [points[0], found.point] : [found.point];
            return draw();
          }
          const isThing = found?.node.size;
          if (isWalking() && found && !isThing && found.node.kind === "Floors") { walker.goal = [found.point[0], found.point[2]]; walker.stuck = 0; }
          // From above, the floor of a room leads into it.
          if (mode === "overview" && found?.node.kind === "Floors") {
            const room = floors[found.node.floor].rooms.find(room => inside([found.point[0], found.point[2]], room.outline));
            if (room) return enter(room);
          }
          chosen = isThing && found.node !== chosen ? found.node : null;
          refresh();
        }
        function gestures(element, { drag, pan, zoom, tap }) {
          const fingers = new Map();
          let start = null;
          element.addEventListener("pointerdown", event => {
            element.setPointerCapture(event.pointerId);
            fingers.set(event.pointerId, [event.clientX, event.clientY]);
            start = fingers.size === 1 ? [event.clientX, event.clientY, event.timeStamp] : null;
          });
          element.addEventListener("pointermove", event => {
            const before = fingers.get(event.pointerId);
            if (!before) return;
            const now = [event.clientX, event.clientY], [x, y] = add(now, before, -1);
            if (start && Math.hypot(now[0] - start[0], now[1] - start[1]) < 6) return;
            start = null;
            fingers.set(event.pointerId, now);
            if (fingers.size === 1) return event.buttons & 6 || event.shiftKey ? pan(x, y) : drag(x, y);
            const other = [...fingers].find(([id]) => id !== event.pointerId)[1];
            pan(x / 2, y / 2);
            zoom(Math.hypot(now[0] - other[0], now[1] - other[1]) / Math.max(Math.hypot(before[0] - other[0], before[1] - other[1]), 1), (now[0] + other[0]) / 2, (now[1] + other[1]) / 2);
          });
          const end = event => {
            fingers.delete(event.pointerId);
            if (start && event.type === "pointerup" && event.button === 0 && event.timeStamp - start[2] < 600) tap(event.clientX, event.clientY);
            start = null;
          };
          element.addEventListener("pointerup", end);
          element.addEventListener("pointercancel", end);
          element.addEventListener("contextmenu", event => event.preventDefault());
          element.addEventListener("wheel", event => {
            event.preventDefault();
            zoom(Math.exp(-clamp(event.deltaY * (event.deltaMode ? 30 : 1), -200, 200) * (event.ctrlKey ? .01 : .0015)), event.clientX, event.clientY);
          }, { passive: false });
        }
        gestures(canvas, {
          drag(x, y) {
            if (isWalking()) {
              const each = 2 * camera.tangent / innerHeight;
              walker.heading -= x * each;
              walker.pitch = clamp(walker.pitch + y * each, -1.3, 1.3);
            } else {
              orbit.turn -= x * .006;
              orbit.rise = clamp(orbit.rise + y * .006, .15, Math.PI / 2 - .01);
            }
            draw();
          },
          pan(x, y) {
            if (isWalking()) return this.drag(x, y);
            const each = 2 * orbit.distance * camera.tangent / innerHeight, right = [Math.cos(orbit.turn), -Math.sin(orbit.turn)], toward = [Math.sin(orbit.turn), Math.cos(orbit.turn)];
            const down = y * each / Math.max(Math.sin(orbit.rise), .3);
            orbit.target[0] = clamp(orbit.target[0] - right[0] * x * each - toward[0] * down, low[0], high[0]);
            orbit.target[2] = clamp(orbit.target[2] - right[1] * x * each - toward[1] * down, low[2], high[2]);
            draw();
          },
          zoom(by) {
            if (isWalking()) {
              const way = [Math.sin(walker.heading), -Math.cos(walker.heading)], steps = Math.round(clamp(Math.log(by) * 30, -12, 12));
              for (let i = 0; i < Math.abs(steps); i++) { walker.at = add(walker.at, way, Math.sign(steps) * .04); push(); }
            } else orbit.distance = clamp(orbit.distance / by, 1.5, radius * 12);
            draw();
          },
          tap,
        });

        let planView = { x: 0, y: 0, scale: 1 };
        function movePlan() {
          for (const drawing of document.querySelectorAll("figure svg")) drawing.style.transform = `translate(${planView.x}px, ${planView.y}px) scale(${planView.scale})`;
        }
        const slide = (x, y) => { planView.x += x; planView.y += y; movePlan(); };
        gestures(find("plans"), {
          drag: slide, pan: slide, tap() {},
          zoom(by, x, y) {
            const figure = document.querySelector("figure.on").getBoundingClientRect(), scale = clamp(planView.scale * by, .5, 20), change = scale / planView.scale;
            planView = { scale, x: (x - figure.left) * (1 - change) + planView.x * change, y: (y - figure.top) * (1 - change) + planView.y * change };
            movePlan();
          },
        });

        const pad = find("stick"), knob = pad.firstElementChild;
        const steer = event => {
          const box = pad.getBoundingClientRect(), way = [(event.clientX - box.left) / box.width * 2 - 1, 1 - (event.clientY - box.top) / box.height * 2];
          const size = Math.max(Math.hypot(...way), 1);
          stick = way.map(value => value / size);
          knob.style.transform = `translate(${stick[0] * 34}px, ${-stick[1] * 34}px)`;
          draw();
        };
        pad.addEventListener("pointerdown", event => { pad.setPointerCapture(event.pointerId); steer(event); });
        pad.addEventListener("pointermove", event => { if (pad.hasPointerCapture(event.pointerId)) steer(event); });
        for (const name of ["pointerup", "pointercancel"]) pad.addEventListener(name, () => { stick = [0, 0]; knob.style.transform = ""; });

        const walkingKeys = ["KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"];
        addEventListener("keydown", event => {
          if (event.metaKey || event.ctrlKey || event.altKey) return;
          if (event.code === "Escape" && mode !== "overview") return choose("overview");
          if (!walkingKeys.includes(event.code)) return;
          if (isWalking()) keys.add(event.code);
          else if (mode === "overview") {
            orbit.turn += (pressed2(event, "ArrowRight", "KeyD") - pressed2(event, "ArrowLeft", "KeyA")) * .1;
            orbit.rise = clamp(orbit.rise + (pressed2(event, "ArrowUp", "KeyW") - pressed2(event, "ArrowDown", "KeyS")) * .08, .15, Math.PI / 2 - .01);
          }
          event.preventDefault();
          draw();
        });
        function pressed2(event, ...names) { return names.includes(event.code) ? 1 : 0; }
        addEventListener("keyup", event => keys.delete(event.code));
        addEventListener("blur", () => keys.clear());
        addEventListener("resize", () => { if (mode) draw(); });
        // A phone takes the graphics memory away when the page waits in the background.
        canvas.addEventListener("webglcontextlost", event => event.preventDefault());
        canvas.addEventListener("webglcontextrestored", () => location.reload());

        frame();
        needsPicture = false;
        choose("overview");
        body.dataset.ready = "yes";
        })().catch(error => {
          // The plans are still there.
          document.body.className = "";
          document.getElementById("note").textContent = "The 3D view did not open: " + error.message;
        });
        </script>
        </body>
        </html>
        """#
}
