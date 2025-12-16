<template>
  <div class="layout">
    <!-- LEFT -->
    <section class="col left">
      <div class="card">
        <div class="card-title">Controls</div>

        <label class="lbl">assembly</label>
        <input class="inp" v-model="assembly" />

        <label class="lbl">gene</label>
        <input class="inp" v-model="gene" />

        <label class="lbl">sampleset</label>
        <input class="inp" v-model="sampleset" />

        <button class="btn" @click="reloadAll">Reload</button>

        <div class="hint">提示：后续把 sampleset 做成 pop 下拉框即可。</div>
      </div>
    </section>

    <!-- MID -->
    <section class="mid">
      <div class="card">
        <div class="card-title">Genome Browser (JBrowse2 iframe)</div>
        <iframe class="jbrowseFrame" :src="jbrowseSrc"></iframe>
      </div>
    </section>

    <!-- RIGHT -->
    <section class="col right">
      <div class="card">
        <div class="card-title">Gene Summary</div>
        <div v-if="geneErr" class="err">{{ geneErr }}</div>
        <pre v-else class="pre">{{ pretty(geneJson) }}</pre>
      </div>

      <div class="card">
        <div class="card-title">Expression (FPKM)</div>
        <div v-if="exprErr" class="err">{{ exprErr }}</div>
        <pre v-else class="pre">{{ pretty(exprJson) }}</pre>
      </div>

      <div class="card">
        <div class="card-title">Variants (Region)</div>
        <div v-if="varErr" class="err">{{ varErr }}</div>
        <pre v-else class="pre">{{ pretty(varJson) }}</pre>
      </div>
    </section>
  </div>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'

const route = useRoute()
const router = useRouter()

const apiBase = import.meta.env.VITE_API_BASE || 'http://10.2.18.77:8787/api/v1'
const jbrowseBase = import.meta.env.VITE_JBROWSE_URL || 'http://10.2.18.77:7477/jbrowse2/'

const assembly = ref(route.params.assembly || 'it97')
const gene = ref(route.params.gene || 'Vigun01g000110.1')
const sampleset = ref(route.query.sampleset || 'all')

const geneJson = ref(null)
const exprJson = ref(null)
const varJson = ref(null)

const geneErr = ref('')
const exprErr = ref('')
const varErr = ref('')

function pretty(obj) {
  try { return JSON.stringify(obj, null, 2) } catch { return String(obj) }
}

async function getJson(url) {
  const r = await fetch(url)
  if (!r.ok) throw new Error(`HTTP ${r.status} ${r.statusText}`)
  return await r.json()
}

// 由 gene summary 的 location 计算 JBrowse loc
const jbrowseSrc = computed(() => {
  // 默认先锁到 it97K（即使还没拿到 geneJson）
  const defaultAssemblyName = 'vigun.IT97K-499-35.gnm1'

  const loc = geneJson.value?.location
  const assemblyName = (loc?.seqid?.startsWith('vigun.') ? geneJson.value?.location?.seqid?.split('.').slice(0, 4).join('.') : defaultAssemblyName) || defaultAssemblyName

  // 如果拿到 location，就直接打开到该区间；否则给一个默认区间，避免在 iframe 里再点 Launch view
  const seqid = loc?.seqid || `${defaultAssemblyName}.Vu01`
  const start = loc?.start ?? 100000
  const end = loc?.end ?? 110000

  // 注意 jbrowse2/ 后面要 ?assembly=...&loc=...
  return `${jbrowseBase}?assembly=${encodeURIComponent(defaultAssemblyName)}&loc=${encodeURIComponent(seqid)}:${start}..${end}`
})

async function loadGene() {
  geneErr.value = ''
  try {
    geneJson.value = await getJson(`${apiBase}/a/${encodeURIComponent(assembly.value)}/gene/${encodeURIComponent(gene.value)}`)
  } catch (e) {
    geneErr.value = String(e)
    geneJson.value = null
  }
}

async function loadExpr() {
  exprErr.value = ''
  try {
    exprJson.value = await getJson(`${apiBase}/a/${encodeURIComponent(assembly.value)}/expression/gene/${encodeURIComponent(gene.value)}?sampleset=${encodeURIComponent(sampleset.value)}`)
  } catch (e) {
    exprErr.value = String(e)
    exprJson.value = null
  }
}

async function loadVariants() {
  varErr.value = ''
  try {
    const loc = geneJson.value?.location
    if (!loc?.seqid) throw new Error('gene location is missing (seqid/start/end)')
    varJson.value = await getJson(
      `${apiBase}/a/${encodeURIComponent(assembly.value)}/variants/region` +
      `?seqid=${encodeURIComponent(loc.seqid)}&start=${loc.start}&end=${loc.end}&sampleset=${encodeURIComponent(sampleset.value)}`
    )
  } catch (e) {
    varErr.value = String(e)
    varJson.value = null
  }
}

async function reloadAll() {
  // 同步 URL，方便复制分享
  router.replace({ path: `/gene/${assembly.value}/${gene.value}`, query: { sampleset: sampleset.value } })
  await loadGene()
  await loadExpr()
  await loadVariants()
}

onMounted(reloadAll)
</script>

<style scoped>
/* ====== 关键：2:6:2 三栏 + fluid ====== */
.layout{
  display:grid;
  grid-template-columns: 2fr 12fr 2fr;
  gap:12px;
  min-height:100vh;
  padding:12px;
  box-sizing:border-box;
  width:100%;
  max-width:none;
}

.col{
  min-width:260px;
  overflow:auto;
}

.mid{
  min-width:720px;
  overflow:auto;
}

.card{
  border:1px solid #e5e7eb;
  border-radius:12px;
  padding:12px;
  background:#fff;
  box-shadow:0 1px 2px rgba(0,0,0,.04);
  margin-bottom:12px;
}

.card-title{
  font-weight:700;
  margin-bottom:10px;
  text-align:center;
}

.lbl{
  display:block;
  margin:10px 0 6px;
  font-size:12px;
  color:#374151;
  text-transform:lowercase;
}

.inp{
  width:100%;
  padding:10px 12px;
  border:1px solid #e5e7eb;
  border-radius:10px;
  outline:none;
  box-sizing:border-box;
}

.btn{
  width:100%;
  margin-top:12px;
  padding:12px;
  border:1px solid #e5e7eb;
  border-radius:12px;
  background:#fff;
  cursor:pointer;
  font-weight:700;
}

.hint{
  margin-top:10px;
  font-size:12px;
  color:#6b7280;
}

.jbrowseFrame{
  width:100%;
  height:calc(100vh - 110px);
  border:0;
  border-radius:12px;
  overflow:hidden;
}

.pre{
  white-space:pre-wrap;
  word-break:break-word;
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", "Courier New", monospace;
  font-size:12px;
  background:#fafafa;
  border:1px dashed #e5e7eb;
  padding:10px;
  border-radius:10px;
  max-height:33vh;
  overflow:auto;
}

.err{
  color:#b91c1c;
  background:#fef2f2;
  border:1px solid #fecaca;
  padding:10px;
  border-radius:10px;
}
</style>
