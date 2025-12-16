#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

ts="$(date +%F_%H%M%S)"

# --- 1) Patch GenePage.vue ---
GENE_PAGE="src/pages/GenePage.vue"
if [[ ! -f "$GENE_PAGE" ]]; then
  echo "[FATAL] Not found: $GENE_PAGE"
  exit 1
fi

cp -a "$GENE_PAGE" "${GENE_PAGE}.bak.${ts}"

cat > "$GENE_PAGE" <<'VUE'
<template>
  <div class="page">
    <div class="layout">
      <!-- LEFT (16) -->
      <section class="main">
        <div class="card mainCard">
          <div class="cardTitle">Genome Browser (JBrowse2 iframe)</div>
          <iframe
            class="jbrowseFrame"
            :key="jbrowseSrc"
            :src="jbrowseSrc"
            loading="lazy"
          ></iframe>
        </div>
      </section>

      <!-- RIGHT (2) -->
      <aside class="side">
        <div class="card">
          <div class="cardTitle">Gene Summary</div>
          <div v-if="geneErr" class="err">{{ geneErr }}</div>
          <pre v-else class="pre">{{ pretty(geneJson) }}</pre>
        </div>

        <div class="card">
          <div class="cardTitle">Expression (FPKM)</div>
          <div v-if="exprErr" class="err">{{ exprErr }}</div>
          <pre v-else class="pre">{{ pretty(exprJson) }}</pre>
        </div>

        <div class="card">
          <div class="cardTitle">Variants (Region)</div>
          <div v-if="varErr" class="err">{{ varErr }}</div>
          <pre v-else class="pre">{{ pretty(varJson) }}</pre>
        </div>

        <!-- Controls moved to the bottom -->
        <div class="card controlsCard">
          <div class="cardTitle">Controls</div>

          <label class="lbl">assembly</label>
          <input class="inp" v-model="assemblyInput" />

          <label class="lbl">gene</label>
          <input class="inp" v-model="geneInput" />

          <label class="lbl">sampleset</label>
          <input class="inp" v-model="samplesetInput" />

          <button class="btn" @click="reloadRoute">Reload</button>

          <div class="hint">提示：后续把 sampleset 做成 pop 下拉框即可。</div>
        </div>
      </aside>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'

type GeneLoc = {
  seqid: string
  start: number
  end: number
  strand?: string
}

type GeneSummary = {
  assembly?: string
  gene_id?: string
  name?: string
  location?: GeneLoc
  [k: string]: any
}

const route = useRoute()
const router = useRouter()

// ---- params / query ----
const assemblyParam = computed(() => String(route.params.assembly ?? 'it97'))
const geneParam = computed(() => String(route.params.gene ?? route.params.gene_id ?? 'Vigun01g000110.1'))
const samplesetParam = computed(() => String(route.query.sampleset ?? 'all'))

const assemblyInput = ref(assemblyParam.value)
const geneInput = ref(geneParam.value)
const samplesetInput = ref(samplesetParam.value)

// ---- env / constants ----
const API_BASE = import.meta.env.VITE_API_BASE || '/api/v1'

// 你的 JBrowse base（走 Tripal/Apache 反代的 7477）
const JBROWSE_BASE = import.meta.env.VITE_JBROWSE_URL || 'http://10.2.18.77:7477/jbrowse2/'

// 这里先硬编码 it97；后续可以用 /api/v1/assemblies 拉一个 map
const JBROWSE_ASM_MAP: Record<string, string> = {
  it97: 'vigun.IT97K-499-35.gnm1',
}

// ---- state ----
const geneJson = ref<GeneSummary | null>(null)
const exprJson = ref<any>(null)
const varJson = ref<any>(null)

const geneErr = ref('')
const exprErr = ref('')
const varErr = ref('')

// ---- helpers ----
function pretty(x: any) {
  return JSON.stringify(x, null, 2)
}

async function getJson(url: string) {
  const r = await fetch(url, { cache: 'no-store' })
  if (!r.ok) {
    const t = await r.text().catch(() => '')
    throw new Error(`${r.status} ${r.statusText}${t ? ' :: ' + t : ''}`)
  }
  return r.json()
}

function clampStart(x: number) {
  return x < 1 ? 1 : x
}

// ---- compute jbrowse loc from gene location ----
const jbrowseAssembly = computed(() => JBROWSE_ASM_MAP[assemblyParam.value] || JBROWSE_ASM_MAP['it97'])

const jbrowseLoc = computed(() => {
  const loc = geneJson.value?.location
  if (!loc?.seqid || !loc.start || !loc.end) return ''
  const flank = 2000
  const s = clampStart(loc.start - flank)
  const e = loc.end + flank
  return `${loc.seqid}:${s}..${e}`
})

const jbrowseSrc = computed(() => {
  const p = new URLSearchParams()
  p.set('assembly', jbrowseAssembly.value)
  if (jbrowseLoc.value) p.set('loc', jbrowseLoc.value)
  // 你要是还想强制显示 track selector，可以加：p.set('tracklist', '1')
  return `${JBROWSE_BASE}?${p.toString()}`
})

// ---- load all panels ----
async function loadAll() {
  geneErr.value = exprErr.value = varErr.value = ''
  geneJson.value = exprJson.value = varJson.value = null

  const asm = assemblyParam.value
  const gene = geneParam.value
  const sampleset = samplesetParam.value

  try {
    // Gene summary：要求后端返回 location(seqid/start/end)
    geneJson.value = await getJson(`${API_BASE}/a/${encodeURIComponent(asm)}/gene/${encodeURIComponent(gene)}`)
  } catch (e: any) {
    geneErr.value = `Failed to fetch gene summary: ${e?.message || e}`
  }

  try {
    exprJson.value = await getJson(`${API_BASE}/a/${encodeURIComponent(asm)}/expression/gene/${encodeURIComponent(gene)}?sampleset=${encodeURIComponent(sampleset)}`)
  } catch (e: any) {
    exprErr.value = `Failed to fetch expression: ${e?.message || e}`
  }

  // Variants：优先用 gene location 变成 region 查询（比 /variants/gene 更通用）
  const loc = geneJson.value?.location
  if (!loc?.seqid || !loc.start || !loc.end) {
    varErr.value = 'Error: gene location is missing (seqid/start/end)'
    return
  }

  try {
    const flank = 2000
    const s = clampStart(loc.start - flank)
    const e = loc.end + flank
    varJson.value = await getJson(
      `${API_BASE}/a/${encodeURIComponent(asm)}/variants/region?seqid=${encodeURIComponent(loc.seqid)}&start=${s}&end=${e}&sampleset=${encodeURIComponent(sampleset)}`
    )
  } catch (e: any) {
    varErr.value = `Failed to fetch variants: ${e?.message || e}`
  }
}

function reloadRoute() {
  // 你想让首页也直接进视图：路由上保持 gene 页面即可
  router.push({
    path: `/gene/${encodeURIComponent(assemblyInput.value)}/${encodeURIComponent(geneInput.value)}`,
    query: { sampleset: samplesetInput.value || 'all' },
  })
}

// sync inputs when route changes
watch(
  () => route.fullPath,
  () => {
    assemblyInput.value = assemblyParam.value
    geneInput.value = geneParam.value
    samplesetInput.value = samplesetParam.value
    loadAll()
  },
  { immediate: true }
)
</script>

<style scoped>
/* ====== 关键：左大右小（16:2），JBrowse 占满左侧 ====== */
.page{
  width: 100vw;
  height: 100vh;
  padding: 12px;
  box-sizing: border-box;
}

.layout{
  height: 100%;
  display: grid;
  grid-template-columns: 16fr 2fr;   /* 16:2 */
  gap: 12px;
}

.main, .side{
  min-width: 0;
  overflow: hidden;
}

.side{
  display: flex;
  flex-direction: column;
  gap: 12px;
  overflow: auto;
}

/* cards */
.card{
  border: 1px solid #e5e7eb;
  border-radius: 12px;
  padding: 12px;
  background: #fff;
  box-sizing: border-box;
}

.cardTitle{
  font-weight: 700;
  text-align: center;
  margin-bottom: 10px;
}

/* make main card fill */
.mainCard{
  height: 100%;
  display: flex;
  flex-direction: column;
}

.jbrowseFrame{
  width: 100%;
  flex: 1;
  border: 0;
  border-radius: 12px;
}

/* controls */
.controlsCard{
  margin-top: auto;
}

.lbl{
  display: block;
  font-size: 12px;
  margin: 10px 0 4px;
  color: #333;
}

.inp{
  width: 100%;
  box-sizing: border-box;
  border: 1px solid #d1d5db;
  border-radius: 10px;
  padding: 8px 10px;
}

.btn{
  margin-top: 12px;
  width: 100%;
  border: 1px solid #111827;
  border-radius: 10px;
  padding: 10px;
  background: #fff;
  cursor: pointer;
  font-weight: 700;
}

.pre{
  white-space: pre-wrap;
  word-break: break-word;
  max-height: 260px;
  overflow: auto;
  font-size: 12px;
}

.err{
  color: #b91c1c;
  background: #fee2e2;
  border: 1px solid #fecaca;
  border-radius: 10px;
  padding: 10px;
  font-size: 12px;
}

.hint{
  margin-top: 10px;
  font-size: 12px;
  color: #6b7280;
  text-align: center;
}
</style>
VUE

echo "[OK] Patched $GENE_PAGE"

# --- 2) Make homepage auto redirect to full view (remove the form page) ---
HOME_FILE="$(grep -R -l "Bio-Vue MVP" src 2>/dev/null | head -1 || true)"
if [[ -n "${HOME_FILE}" && -f "${HOME_FILE}" ]]; then
  cp -a "${HOME_FILE}" "${HOME_FILE}.bak.${ts}"

  cat > "${HOME_FILE}" <<'VUE'
<template>
  <div style="height:100vh;"></div>
</template>

<script setup lang="ts">
import { onMounted } from 'vue'
import { useRouter } from 'vue-router'

const router = useRouter()

onMounted(() => {
  router.replace({ path: '/gene/it97/Vigun01g000110.1', query: { sampleset: 'all' } })
})
</script>
VUE

  echo "[OK] Patched home redirect: ${HOME_FILE}"
else
  echo "[WARN] Cannot find a file containing 'Bio-Vue MVP' to patch homepage. Skip."
fi

echo
echo "Next:"
echo "  npm run dev -- --host 0.0.0.0"
