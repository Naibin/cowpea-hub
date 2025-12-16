#!/usr/bin/env bash
set -euo pipefail

# ---- config (按需改) ----
API_HOST_DEFAULT="http://127.0.0.1:8787"   # 你的 FastAPI 8787（建议同机先用 127.0.0.1）
APP_PORT_DEFAULT="5173"

# ---- sanity check ----
test -f package.json || { echo "ERROR: run this inside your Vite project dir (package.json not found)"; exit 1; }

echo "[1/6] install deps..."
npm i vue-router@4 pinia axios

echo "[2/6] write env..."
cat > .env.development <<EOF
VITE_API_HOST=${API_HOST_DEFAULT}
VITE_API_BASE=/api/v1
VITE_JBROWSE_IFRAME_URL=http://10.2.18.77:7477/jbrowse2/
VITE_DEV_PORT=${APP_PORT_DEFAULT}
EOF

echo "[3/6] patch vite.config.ts (dev proxy + host)..."
cat > vite.config.ts <<'EOF'
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

export default defineConfig(({ mode }) => {
  const devPort = Number(process.env.VITE_DEV_PORT || 5173)

  return {
    plugins: [vue()],
    server: {
      host: true,              // 监听 0.0.0.0，便于内网访问
      port: devPort,
      strictPort: true,
      proxy: {
        // 让前端用 /api/v1/... 调用后端，避免 CORS
        '/api': {
          target: process.env.VITE_API_HOST || 'http://127.0.0.1:8787',
          changeOrigin: true,
        },
      },
    },
  }
})
EOF

echo "[4/6] scaffold src structure..."
mkdir -p src/api src/pages src/components src/stores src/router

cat > src/main.ts <<'EOF'
import { createApp } from 'vue'
import { createPinia } from 'pinia'
import router from './router'
import App from './App.vue'
import './style.css'

createApp(App).use(createPinia()).use(router).mount('#app')
EOF

cat > src/App.vue <<'EOF'
<template>
  <router-view />
</template>
EOF

cat > src/router/index.ts <<'EOF'
import { createRouter, createWebHistory } from 'vue-router'
import Home from '../pages/Home.vue'
import GenePage from '../pages/GenePage.vue'

export default createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', component: Home },
    // 你的 gene page：/gene/<assembly>/<gene_id>
    { path: '/gene/:assembly/:geneId', component: GenePage, props: true },
  ],
})
EOF

cat > src/api/client.ts <<'EOF'
import axios from 'axios'

const API_HOST = import.meta.env.VITE_API_HOST || 'http://127.0.0.1:8787'
const API_BASE = import.meta.env.VITE_API_BASE || '/api/v1'

// 开发期建议走 Vite proxy：baseURL = ''，只用相对路径 /api/...
// 生产期如果前后端不同域名，再把 baseURL 切到 API_HOST。
const useProxy = true

export const api = axios.create({
  baseURL: useProxy ? '' : `${API_HOST}${API_BASE}`,
  timeout: 60000,
})

// 统一组装路径
export function apiPath(path: string) {
  // path 传入如 "/a/it97/gene/XXX"
  return `${API_BASE}${path}`
}
EOF

cat > src/api/endpoints.ts <<'EOF'
import { api, apiPath } from './client'

export async function getAssemblies() {
  const r = await api.get(apiPath('/assemblies'))
  return r.data
}

export async function getGene(assembly: string, geneId: string) {
  const r = await api.get(apiPath(`/a/${encodeURIComponent(assembly)}/gene/${encodeURIComponent(geneId)}`))
  return r.data
}

export async function getExpressionIT97(geneId: string) {
  const r = await api.get(apiPath(`/it97/expression/gene/${encodeURIComponent(geneId)}`))
  return r.data
}

export async function getVariantsRegion(params: { seqid: string; start: number; end: number; sampleset: string }) {
  const q = new URLSearchParams({
    seqid: params.seqid,
    start: String(params.start),
    end: String(params.end),
    sampleset: params.sampleset,
  })
  const r = await api.get(apiPath(`/it97/variants/region?${q.toString()}`))
  return r.data
}
EOF

cat > src/pages/Home.vue <<'EOF'
<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'

const router = useRouter()
const assembly = ref('it97')
const geneId = ref('Vigun01g000100.1')

function go() {
  router.push(`/gene/${encodeURIComponent(assembly.value)}/${encodeURIComponent(geneId.value)}`)
}
</script>

<template>
  <div class="p-4">
    <h1 class="text-xl font-bold mb-4">Bio-Vue MVP</h1>

    <div class="card">
      <div class="row">
        <label>assembly</label>
        <input v-model="assembly" />
      </div>
      <div class="row">
        <label>gene_id</label>
        <input v-model="geneId" />
      </div>
      <button class="btn" @click="go">Open Gene Page</button>
      <p class="hint">后端默认从 <code>/api/v1</code> 走 Vite proxy → 8787</p>
    </div>
  </div>
</template>

<style scoped>
.p-4{padding:16px}
.card{max-width:720px;border:1px solid #ddd;border-radius:12px;padding:16px}
.row{display:flex;gap:12px;align-items:center;margin:10px 0}
label{width:90px;color:#444}
input{flex:1;padding:8px;border:1px solid #ccc;border-radius:8px}
.btn{padding:8px 12px;border:1px solid #333;border-radius:10px;background:#fff;cursor:pointer}
.hint{color:#666;margin-top:10px}
code{background:#f5f5f5;padding:2px 6px;border-radius:6px}
</style>
EOF

cat > src/components/Panel.vue <<'EOF'
<script setup lang="ts">
defineProps<{ title: string }>()
</script>

<template>
  <div class="panel">
    <div class="panel-title">{{ title }}</div>
    <div class="panel-body">
      <slot />
    </div>
  </div>
</template>

<style scoped>
.panel{border:1px solid #ddd;border-radius:14px;overflow:hidden;background:#fff}
.panel-title{padding:10px 12px;font-weight:700;border-bottom:1px solid #eee}
.panel-body{padding:12px}
</style>
EOF

cat > src/pages/GenePage.vue <<'EOF'
<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import Panel from '../components/Panel.vue'
import { getGene, getExpressionIT97, getVariantsRegion } from '../api/endpoints'

const route = useRoute()

const assembly = computed(() => String(route.params.assembly || 'it97'))
const geneId = computed(() => String(route.params.geneId || ''))

// 左栏
const sampleset = ref('all') // 你后面可以改成 pop_05 / pop_07 等
const jbrowseUrl = computed(() => String(import.meta.env.VITE_JBROWSE_IFRAME_URL || ''))

// 右栏数据
const loading = ref(false)
const err = ref<string | null>(null)

const gene = ref<any>(null)
const expression = ref<any>(null)
const variants = ref<any>(null)

// 你后端 gene endpoint 返回的坐标字段不确定，这里做“弱假设”
// 你一会儿根据真实返回把这里改一下（不要装懂：这个需要你给一次返回样例）
function inferRegionFromGene(g: any): { seqid: string; start: number; end: number } | null {
  // 常见字段名猜测：seqid/chrom, start, end
  const seqid = g?.seqid || g?.chrom || g?.chr || g?.contig
  const start = Number(g?.start)
  const end = Number(g?.end)
  if (!seqid || !Number.isFinite(start) || !Number.isFinite(end)) return null
  return { seqid, start, end }
}

async function loadAll() {
  loading.value = true
  err.value = null
  try {
    gene.value = await getGene(assembly.value, geneId.value)
    expression.value = await getExpressionIT97(geneId.value)

    const region = inferRegionFromGene(gene.value)
    if (region) {
      // variants 通常只抓 gene ± 2kb 先够用，避免一次 tabix 拉太大
      const pad = 2000
      variants.value = await getVariantsRegion({
        seqid: region.seqid,
        start: Math.max(1, region.start - pad),
        end: region.end + pad,
        sampleset: sampleset.value,
      })
    } else {
      variants.value = { note: 'No region inferred from gene response. Please map fields.' }
    }
  } catch (e: any) {
    err.value = e?.message || String(e)
  } finally {
    loading.value = false
  }
}

onMounted(loadAll)
</script>

<template>
  <div class="wrap">
    <!-- Left -->
    <div class="col left">
      <Panel title="Controls">
        <div class="kv"><span>assembly</span><code>{{ assembly }}</code></div>
        <div class="kv"><span>gene</span><code>{{ geneId }}</code></div>

        <div class="kv">
          <span>sampleset</span>
          <input v-model="sampleset" />
        </div>

        <button class="btn" @click="loadAll" :disabled="loading">Reload</button>

        <p class="small">提示：后续把 sampleset 做成 pop 下拉框即可。</p>
      </Panel>
    </div>

    <!-- Middle -->
    <div class="col mid">
      <Panel title="Genome Browser (JBrowse2 iframe)">
        <div v-if="!jbrowseUrl" class="small">
          未配置 JBrowse URL：请在 <code>.env.development</code> 里设 <code>VITE_JBROWSE_IFRAME_URL</code>
        </div>
        <iframe v-else class="jb" :src="jbrowseUrl" />
      </Panel>
    </div>

    <!-- Right -->
    <div class="col right">
      <Panel title="Gene Summary">
        <div v-if="loading">Loading...</div>
        <div v-else-if="err" class="err">{{ err }}</div>
        <pre v-else class="pre">{{ gene }}</pre>
      </Panel>

      <Panel title="Expression (FPKM)">
        <pre class="pre">{{ expression }}</pre>
      </Panel>

      <Panel title="Variants (Region)">
        <pre class="pre">{{ variants }}</pre>
      </Panel>
    </div>
  </div>
</template>

<style scoped>
.wrap{
  height:100vh;
  display:grid;
  grid-template-columns: 320px 1fr 420px;
  gap:12px;
  padding:12px;
  background:#f7f7f7;
  box-sizing:border-box;
}
.col{display:flex;flex-direction:column;gap:12px;min-width:0}
.jb{width:100%;height:calc(100vh - 140px);border:1px solid #ddd;border-radius:12px}
.kv{display:flex;justify-content:space-between;align-items:center;margin:8px 0;gap:10px}
input{flex:1;padding:6px 8px;border:1px solid #ccc;border-radius:8px}
.btn{padding:8px 10px;border:1px solid #333;border-radius:10px;background:#fff;cursor:pointer}
.small{color:#666;font-size:12px;margin-top:8px}
.pre{white-space:pre-wrap;word-break:break-word;background:#fff;border:1px solid #eee;border-radius:10px;padding:10px;max-height:260px;overflow:auto}
.err{color:#b00020}
code{background:#f1f1f1;padding:2px 6px;border-radius:6px}
</style>
EOF

echo "[5/6] ensure style.css exists (optional)..."
test -f src/style.css || cat > src/style.css <<'EOF'
/* keep minimal; you can replace with Tailwind later */
html, body, #app { height: 100%; margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, Arial; }
EOF

echo "[6/6] done."
echo "Run: npm run dev -- --host 0.0.0.0"
