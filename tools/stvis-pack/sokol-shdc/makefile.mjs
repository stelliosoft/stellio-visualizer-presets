// Writes a Makefile that builds sokol-shdc with emcc from the source lists of <sokol-tools>/fibs.ts (build.sh).
import fs from 'node:fs';
const root = process.argv[2];
const txt = fs.readFileSync(`${root}/fibs.ts`, 'utf8');
function arr(name) {
  const m = txt.match(new RegExp(`const ${name} = \\[([\\s\\S]*?)\\]`));
  return [...m[1].matchAll(/'([^']+)'/g)].map(x => x[1]).filter(s => /\.(c|cc|cpp)$/.test(s));
}
const targets = [
  { dir: 'src/shdc', srcs: [...arr('sokol_shdc_sources'), 'main.cc', 'shdc.cc'], defs: ['TINT_BUILD_SPV_READER=1', 'TINT_BUILD_WGSL_WRITER=1', 'FMT_UNICODE=0'] },
  { dir: 'ext/getopt', srcs: ['src/getopt.c'], defs: [] },
  { dir: 'ext/pystring', srcs: ['pystring.cpp'], defs: [] },
  { dir: 'ext/fmt', srcs: ['src/format.cc', 'src/os.cc'], defs: ['FMT_UNICODE=0'] },
  { dir: 'ext/SPIRV-Tools', srcs: arr('spirv_tools_sources').map(s => `source/${s}`), defs: [] },
  { dir: 'ext/glslang', srcs: [...arr('glslslang_common_sources'), '../glslang_osdependent_wasi.cc'], defs: ['ENABLE_OPT=1', 'GLSLANG_OSINCLUDE_UNIX=1'] },
  { dir: 'ext/SPIRV-Cross', srcs: arr('spirv_cross_sources'), defs: [] },
  { dir: 'ext/tint-extract', srcs: arr('tint_sources').map(f => `src/tint/${f}`), defs: ['TINT_BUILD_SPV_READER=1', 'TINT_BUILD_WGSL_WRITER=1'] },
];
const inc = ['src/shdc', 'ext/fmt/include', 'ext/SPIRV-Cross', 'ext/pystring', 'ext/getopt/include', 'ext/glslang',
  'ext/glslang/glslang/Public', 'ext/glslang/glslang/Include', 'ext/glslang/glslang', 'ext/glslang/SPIRV', 'ext/SPIRV-Tools',
  'ext/SPIRV-Tools/include', 'ext/generated', 'ext/SPIRV-Headers/include', 'ext/tint-extract/include', 'ext/tint-extract']
  .map(i => `-I${root}/${i}`).join(' ');
const objs = [];
let rules = '';
for (const t of targets) for (const s of t.srcs) {
  const obj = `obj/${t.dir}/${s}`.replace(/\.\.\//g, 'up/') + '.o';
  objs.push(obj);
  const cc = s.endsWith('.c') ? 'emcc' : 'em++ -std=c++20';
  rules += `${obj}: ${root}/${t.dir}/${s}\n\t@mkdir -p $(dir $@)\n\t${cc} $(OPT) -Wno-everything -fstrict-aliasing -fwasm-exceptions -ffile-prefix-map=${root}=sokol-tools ${t.defs.map(d => '-D' + d).join(' ')} ${inc} -c $< -o $@\n`;
}
fs.writeFileSync('Makefile', `OPT ?= -Os
LDOPT ?= -sALLOW_MEMORY_GROWTH=1 -sMODULARIZE=1 -sEXPORT_ES6=1 -sEXPORT_NAME=SokolShdc -sENVIRONMENT=web,worker,node -sINVOKE_RUN=0 -sEXIT_RUNTIME=0 -sEXPORTED_RUNTIME_METHODS=callMain,FS -sFORCE_FILESYSTEM=1 -sSTACK_SIZE=4MB -fwasm-exceptions
OBJS = ${objs.join(' ')}
all: sokol-shdc.mjs
sokol-shdc.mjs: $(OBJS)
\tem++ $(OPT) $(LDOPT) -o $@ $(OBJS)
${rules}`);
console.log(`${objs.length} objects`);
