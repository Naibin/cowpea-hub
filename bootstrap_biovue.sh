#!/usr/bin/env bash
set -euo pipefail

APP="${1:-bio-vue}"
API_BASE_DEFAULT="http://127.0.0.1:8787/api/v1"
JBROWSE_DEFAULT="http://127.0.0.1:4000/jbrowse2/?"

# 1) 创建 Vue3 + TS 项目（非交互）
npm create vite@latest "$APP" -- --template vue-ts
cd "$APP"

# 2) 依赖
npm i
npm i axios pinia vue-router @vueuse/core

# 3) 环境变量
cat > .env <<EOF
VITE_API_BASE=${API_BASE_DEFAULT}
VITE_JBROWSE_URL=${JBROWSE_DEFAULT}
EOF

cat > .env.example <<EOF
VITE_API_BASE=http://<server>:8787/api/v1
VITE_JBROWSE_URL=http://<server>:<jbrowse_port>/jbrowse2/?
EOF

# 4) 目录结构
mkdir -p src/api src/stores src/components src/pages src/styles

# 5) API client
cat > src/api/client.ts <<'EOF'
import axios from "axios";

export const api = axios.create({
  baseURL: import.meta.env.VITE_API_BASE,
  timeout: 60_000,
});

api.interceptors.response.use(
  (r) => r,
  (err) => {
    const msg =
      err?.response?.data?.detail ||
      err?.response?.data?.message ||
      err?.message ||
      "API error";
    return Promise.reject(new Error(msg));
  }
);
EOF

# 6) API endpoints（按你给的 4 类接口）
cat > src/api/endpoints.ts <<'EOF'
import { api } from "./client";

export type Assembly = { id: string; name?: string; label?: string };

export type GeneSummary = {
  gene_id: string;
  assembly: string;
  seqid: string;
  start: number;
  end: number;
  strand?: string;
  symbol?: string;
  description?: string;
  // 允许后端多字段：你可按实际返回继续补
  [k: string]: any;
};

export type ExpressionRow = {
  sample?: string;
  tissue?: string;
  condition?: string;
  fpkm: number;
  [k: string]: any;
};

export type VariantRow = {
  seqid: string;
  pos: number;
  ref: string;
  alt: string;
  qual?: number;
  info?: any;
  [k: string]: any;
};

export async function listAssemblies(): Promise<Assembly[]> {
  const r = await api.get("/assemblies");
  return r.data;
}

export async function fetchGene(assembly: string, geneId: string): Promise<GeneSummary> {
  const r = await api.get(`/a/${encodeURIComponent(assembly)}/gene/${encodeURIComponent(geneId)}`);
  return r.data;
}

export async function fetchExpressionIT97(geneId: string): Promise<ExpressionRow[]> {
  const r = await api.get(`/it97/expression/gene/${encodeURIComponent(geneId)}`);
  return r.data;
}

export async function fetchVariantsIT97(params: {
  seqid: string;
  start: number;
  end: number;
  sampleset: string;
}): Promise<VariantRow[]> {
  const r = await api.get("/it97/variants/region", { params });
  return r.data;
}
EOF

# 7) Stores
cat > src/stores/ui.ts <<'EOF'
import { defineStore } from "pinia";

export const useUiStore = defineStore("ui", {
  state: () => ({
    assembly: "vigun.IT97K-499-35.gnm1",  // 默认值：你可改成 assemblies[0]
    geneId: "",
    sampleset: "pop_05",
  }),
});
EOF

cat > src/stores/gene.ts <<'EOF'
import { defineStore } from "pinia";
import type { GeneSummary, ExpressionRow, VariantRow } from "@/api/endpoints";
import { fetchGene, fetchExpressionIT97, fetchVariantsIT97 } from "@/api/endpoints";

export const useGeneStore = defineStore("gene", {
  state: () => ({
    loading: false as boolean,
    error: "" as string,
    gene: null as GeneSummary | null,
    expression: [] as ExpressionRow[],
    variants: [] as VariantRow[],
  }),
  actions: {
    async loadAll(assembly: string, geneId: string, sampleset: string) {
      this.loading = true;
      this.error = "";
      this.gene = null;
      this.expression = [];
      this.variants = [];
      try {
        const gene = await fetchGene(assembly, geneId);
        this.gene = gene;

        // 表达量、变异：并行拉取（表达量不依赖坐标；变异依赖坐标）
        const [expr, vars] = await Promise.all([
          fetchExpressionIT97(geneId).catch(() => []),
          fetchVariantsIT97({
            seqid: gene.seqid,
            start: gene.start,
            end: gene.end,
            sampleset,
          }).catch(() => []),
        ]);
        this.expression = expr as any;
        this.variants = vars as any;
      } catch (e: any) {
        this.error = e?.message || "Load failed";
      } finally {
        this.loading = false;
      }
    },
  },
});
EOF

# 8) Router + Pages
cat > src/router.ts <<'EOF'
import { createRouter, createWebHistory } from "vue-router";
import GenePage from "@/pages/GenePage.vue";

export default createRouter({
  history: createWebHistory(),
  routes: [
    { path: "/", redirect: "/gene" },
    { path: "/gene", component: GenePage },
    { path: "/a/:assembly/gene/:geneId", component: GenePage },
  ],
});
EOF

cat > src/pages/GenePage.vue <<'EOF'
<template>
  <div class="app">
    <header class="topbar">
      <div class="title">Bio-Vue Gene Page (MVP)</div>
      <div class="hint">API: {{ apiBase }}</div>
    </header>

    <main class="grid">
      <section class="left">
        <GeneSearchPanel />
      </section>

      <section class="center">
        <JBrowseFrame />
      </section>

      <section class="right">
        <GenePanels />
      </section>
    </main>
  </div>
</template>

<script setup lang="ts">
import GeneSearchPanel from "@/components/GeneSearchPanel.vue";
import JBrowseFrame from "@/components/JBrowseFrame.vue";
import GenePanels from "@/components/GenePanels.vue";
const apiBase = import.meta.env.VITE_API_BASE;
</script>
EOF

# 9) Components
cat > src/components/GeneSearchPanel.vue <<'EOF'
<template>
  <div class="panel">
    <h3>Gene / Pop 选择</h3>

    <div class="row">
      <label>Assembly</label>
      <select v-model="ui.assembly">
        <option v-for="a in assemblies" :key="a.id" :value="a.id">
          {{ a.label || a.name || a.id }}
        </option>
      </select>
    </div>

    <div class="row">
      <label>Gene ID</label>
      <input v-model.trim="ui.geneId" placeholder="e.g. Vigun01g090800.1" @keydown.enter="go" />
    </div>

    <div class="row">
      <label>SampleSet</label>
      <select v-model="ui.sampleset">
        <option value="pop_01">pop_01</option>
        <option value="pop_02">pop_02</option>
        <option value="pop_03">pop_03</option>
        <option value="pop_04">pop_04</option>
        <option value="pop_05">pop_05</option>
        <option value="pop_06">pop_06</option>
        <option value="pop_07">pop_07</option>
        <option value="pop_08">pop_08</option>
        <option value="pop_09">pop_09</option>
        <option value="pop_10">pop_10</option>
      </select>
    </div>

    <div class="row">
      <button class="btn" @click="go" :disabled="!ui.geneId">打开 Gene Page</button>
      <button class="btn ghost" @click="load" :disabled="!ui.geneId">刷新右侧面板</button>
    </div>

    <p class="small">
      说明：MVP 先按 GeneID 精确查。若要像 gene.iobio 那样“搜索+候选列表”，建议后端补一个
      <code>/api/v1/search?query=</code>。
    </p>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from "vue";
import { useRouter, useRoute } from "vue-router";
import { useUiStore } from "@/stores/ui";
import { useGeneStore } from "@/stores/gene";
import { listAssemblies, type Assembly } from "@/api/endpoints";

const ui = useUiStore();
const gene = useGeneStore();
const router = useRouter();
const route = useRoute();
const assemblies = ref<Assembly[]>([]);

async function initAssemblies() {
  try {
    assemblies.value = await listAssemblies();
    if (assemblies.value.length && !assemblies.value.find(x => x.id === ui.assembly)) {
      ui.assembly = assemblies.value[0].id;
    }
  } catch {
    // assemblies 拉不到也不阻塞 MVP
    assemblies.value = [{ id: ui.assembly }];
  }
}

function go() {
  router.push(`/a/${encodeURIComponent(ui.assembly)}/gene/${encodeURIComponent(ui.geneId)}`);
  load();
}

function load() {
  if (!ui.geneId) return;
  gene.loadAll(ui.assembly, ui.geneId, ui.sampleset);
}

// 路由直达时自动加载
onMounted(async () => {
  await initAssemblies();

  const assembly = (route.params.assembly as string) || "";
  const geneId = (route.params.geneId as string) || "";

  if (assembly) ui.assembly = assembly;
  if (geneId) ui.geneId = geneId;

  if (ui.geneId) load();
});
</script>
EOF

cat > src/components/JBrowseFrame.vue <<'EOF'
<template>
  <div class="panel">
    <h3>Browser</h3>
    <div v-if="!gene.gene" class="empty">输入 Gene ID 后加载。中间先 iframe，后续再做 embed。</div>

    <iframe
      v-else
      class="jbrowse"
      :src="jbrowseUrl"
      referrerpolicy="no-referrer"
    />
  </div>
</template>

<script setup lang="ts">
import { computed } from "vue";
import { useGeneStore } from "@/stores/gene";

const gene = useGeneStore();
const base = import.meta.env.VITE_JBROWSE_URL;

// 你需要让 JBrowse2 支持 loc 参数；不同部署可能是 ?loc= 或 #loc=
const jbrowseUrl = computed(() => {
  const g = gene.gene;
  if (!g) return base;
  const pad = 5000;
  const s = Math.max(1, Number(g.start) - pad);
  const e = Number(g.end) + pad;
  const loc = `${g.seqid}:${s}..${e}`;
  // 常见用法：?loc=chr:start..end
  const sep = base.includes("?") ? "&" : "?";
  return `${base}${sep}loc=${encodeURIComponent(loc)}`;
});
</script>
EOF

cat > src/components/GenePanels.vue <<'EOF'
<template>
  <div class="panel">
    <h3>Gene Panels</h3>

    <div v-if="gene.loading" class="loading">Loading…</div>
    <div v-else-if="gene.error" class="error">{{ gene.error }}</div>
    <div v-else-if="!gene.gene" class="empty">右侧面板会显示 Gene Summary / Expression / Variants。</div>

    <template v-else>
      <div class="block">
        <h4>Summary</h4>
        <div class="kv"><span>gene_id</span><span>{{ gene.gene.gene_id || gene.gene.geneId || '-' }}</span></div>
        <div class="kv"><span>assembly</span><span>{{ gene.gene.assembly }}</span></div>
        <div class="kv"><span>location</span><span>{{ gene.gene.seqid }}:{{ gene.gene.start }}..{{ gene.gene.end }} {{ gene.gene.strand || '' }}</span></div>
        <div class="kv" v-if="gene.gene.symbol"><span>symbol</span><span>{{ gene.gene.symbol }}</span></div>
        <div class="desc" v-if="gene.gene.description">{{ gene.gene.description }}</div>
      </div>

      <div class="block">
        <h4>Expression (FPKM)</h4>
        <div v-if="gene.expression.length===0" class="small">（无数据或接口暂未返回）</div>
        <table v-else class="table">
          <thead><tr><th>tissue/sample</th><th>FPKM</th></tr></thead>
          <tbody>
            <tr v-for="(r,i) in gene.expression" :key="i">
              <td>{{ r.tissue || r.sample || r.condition || 'NA' }}</td>
              <td>{{ Number(r.fpkm).toFixed(3) }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="block">
        <h4>Variants (region)</h4>
        <div v-if="gene.variants.length===0" class="small">（无数据或区间无变异）</div>
        <div v-else class="scroll">
          <table class="table">
            <thead><tr><th>pos</th><th>ref</th><th>alt</th></tr></thead>
            <tbody>
              <tr v-for="(v,i) in gene.variants" :key="i">
                <td>{{ v.pos }}</td>
                <td>{{ v.ref }}</td>
                <td>{{ v.alt }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p class="small">
          注意：如果你后端返回的是 VCF 文本/TSV，而不是 JSON，请在 adapter 侧统一成 JSON（前端会轻很多）。
        </p>
      </div>
    </template>
  </div>
</template>

<script setup lang="ts">
import { useGeneStore } from "@/stores/gene";
const gene = useGeneStore();
</script>
EOF

# 10) 样式
cat > src/styles/app.css <<'EOF'
:root { font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, Arial; }
body { margin: 0; background: #0b0f14; color: #e6edf3; }
code { background: rgba(255,255,255,0.06); padding: 2px 6px; border-radius: 6px; }

.app { height: 100vh; display: flex; flex-direction: column; }
.topbar { display: flex; justify-content: space-between; align-items: center; padding: 10px 14px; border-bottom: 1px solid rgba(255,255,255,0.08); }
.title { font-weight: 700; }
.hint { opacity: .7; font-size: 12px; }

.grid { flex: 1; display: grid; grid-template-columns: 320px 1fr 420px; gap: 10px; padding: 10px; min-height: 0; }
.left, .center, .right { min-height: 0; }

.panel { background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.08); border-radius: 14px; padding: 12px; height: 100%; box-sizing: border-box; overflow: auto; }
.panel h3 { margin: 0 0 10px 0; font-size: 14px; opacity: .9; }
.block { margin-top: 10px; padding-top: 10px; border-top: 1px dashed rgba(255,255,255,0.12); }
.block h4 { margin: 0 0 8px 0; font-size: 13px; opacity: .9; }

.row { display: grid; grid-template-columns: 90px 1fr; gap: 8px; align-items: center; margin: 10px 0; }
label { font-size: 12px; opacity: .85; }
input, select { width: 100%; padding: 8px 10px; border-radius: 10px; border: 1px solid rgba(255,255,255,0.12); background: rgba(0,0,0,0.2); color: #e6edf3; }

.btn { padding: 8px 10px; border-radius: 10px; border: 1px solid rgba(255,255,255,0.18); background: rgba(255,255,255,0.08); color: #e6edf3; cursor: pointer; }
.btn:disabled { opacity: .4; cursor: not-allowed; }
.ghost { background: transparent; }

.small { font-size: 12px; opacity: .75; line-height: 1.35; }
.kv { display: grid; grid-template-columns: 90px 1fr; gap: 8px; font-size: 12px; margin: 6px 0; }
.desc { font-size: 12px; opacity: .85; margin-top: 8px; line-height: 1.35; }

.table { width: 100%; border-collapse: collapse; font-size: 12px; }
.table th, .table td { padding: 6px 8px; border-bottom: 1px solid rgba(255,255,255,0.08); text-align: left; }
.scroll { max-height: 260px; overflow: auto; border: 1px solid rgba(255,255,255,0.08); border-radius: 12px; }

.jbrowse { width: 100%; height: calc(100% - 28px); border: 1px solid rgba(255,255,255,0.08); border-radius: 12px; background: #000; }
.loading { font-size: 12px; opacity: .8; }
.error { color: #ff9da1; font-size: 12px; }
.empty { font-size: 12px; opacity: .7; padding: 8px 0; }

@media (max-width: 1200px) {
  .grid { grid-template-columns: 1fr; }
}
EOF

# 11) main.ts / App.vue
cat > src/main.ts <<'EOF'
import { createApp } from "vue";
import { createPinia } from "pinia";
import router from "./router";
import "./styles/app.css";
import App from "./App.vue";

createApp(App).use(createPinia()).use(router).mount("#app");
EOF

cat > src/App.vue <<'EOF'
<template>
  <RouterView />
</template>
EOF

echo
echo "✅ Done."
echo "Next:"
echo "  cd $APP"
echo "  # edit .env (VITE_API_BASE / VITE_JBROWSE_URL)"
echo "  npm run dev -- --host 0.0.0.0 --port 5173"

