<template>
  <div class="page">
    <div class="layout">
      <section class="main">
        <div class="card mainCard">
          <div class="cardHeader">
            <span class="cardTitle">Genome Browser</span>
            <span v-if="loading" class="tag loading-tag">Loading...</span>
            <span v-else-if="geneJson" class="tag success-tag">Ready</span>
            <span v-else class="tag info-tag">Waiting</span>
          </div>
          <div v-if="loading" class="skeleton-box" style="height: 100%"></div>
          <iframe v-else-if="jbrowseSrc" class="jbrowseFrame" :src="jbrowseSrc" loading="lazy"></iframe>
          <div v-else class="empty-state">
            <div class="empty-icon">🧬</div>
            <h3>Cowpea Gene Search</h3>
            <p>Current Assembly: <b>{{ currentAssemblyName }}</b></p>
            <div class="examples" v-if="assemblyInput === 'it97'">
              Try: <span @click="fillExample('it97', 'Vigun01g000100.1')" class="link">Vigun01g000100.1</span>
            </div>
          </div>
        </div>
      </section>

      <aside class="side">
        <div class="card controlsCard">
          <div class="cardTitle">Smart Search</div>
          
          <div class="form-group">
            <label>Assembly</label>
            <select class="inp" v-model="assemblyInput" @change="handleAssemblyChange">
              <option v-for="asm in assemblyList" :key="asm.id" :value="asm.id">
                {{ asm.name }} ({{ asm.id }})
              </option>
            </select>
          </div>

          <div class="form-group">
            <label>Search Gene / Function</label>
            <div class="search-wrapper" ref="searchContainer">
              <input 
                class="inp" 
                v-model="searchInput" 
                @input="handleInput"
                @focus="handleFocus" 
                placeholder="Type gene ID or keyword..." 
                @keydown.down.prevent="onArrowDown"
                @keydown.up.prevent="onArrowUp"
                @keydown.enter.prevent="onEnter"
              />
              
              <div 
                v-show="showSuggestions && suggestions.length > 0" 
                class="suggestions-box"
                :style="{ height: boxHeight + 'px' }"
                ref="suggestionsBox"
              >
                <div class="list-content">
                  <div 
                    v-for="(item, index) in suggestions" 
                    :key="item.id + item.assembly" 
                    class="suggestion-item"
                    :class="{ 'active': index === selectedIndex }"
                    @click="selectResult(item)"
                    @mouseover="selectedIndex = index"
                  >
                    <div class="s-header">
                      <span class="s-id">{{ item.id }}</span>
                      <span class="s-badge">{{ item.assembly }}</span>
                    </div>
                    <div class="s-desc" :title="item.description">{{ item.description || 'No description' }}</div>
                  </div>
                </div>
                <div class="resize-handle" @mousedown="startResize"><div class="handle-icon"></div></div>
              </div>
            </div>
          </div>

          <div class="form-group">
            <label>SampleSet</label>
            <select class="inp" v-model="samplesetInput" @change="reloadRoute">
              <option value="all">all</option>
              <option value="pop_05">pop_05</option>
            </select>
          </div>

          <button class="btn" @click="onEnter" :disabled="loading">
            {{ loading ? 'Loading...' : 'Go' }}
          </button>
        </div>

        <div class="card">
          <div class="cardTitle">Summary</div>
          <div v-if="loading"><div class="skeleton-text" style="width: 60%"></div></div>
          <div v-else-if="!geneJson" class="hint">No gene selected</div>
          <div v-else class="kv-list">
             <div class="kv"><span>ID:</span> <b>{{ geneJson.gene_id }}</b></div>
             <div class="kv"><span>Name:</span> <span>{{ geneJson.name || '-' }}</span></div>
             <div class="kv"><span>Loc:</span> <span>{{ geneJson.location?.seqid }}:{{ geneJson.location?.start }}..{{ geneJson.location?.end }}</span></div>
             <div class="desc-box" v-if="geneJson.description"><strong>Note:</strong> {{ geneJson.description }}</div>
             <div style="margin-top: 10px;">
                <button class="btn-outline" @click="downloadFasta">⬇️ Download FASTA</button>
             </div>
          </div>
        </div>

        <div class="card" style="flex: 1; min-height: 200px; display: flex; flex-direction: column;">
           <div class="cardTitle">Variants <span v-if="varJson" class="badge">{{ varJson.count || 0 }}</span></div>
           <div v-if="!varJson" class="hint">Loading/Empty...</div>
           <div v-else class="table-container">
             <table class="data-table">
               <thead><tr><th>Pos</th><th>Ref</th><th>Alt</th><th>Info</th></tr></thead>
               <tbody>
                 <tr v-for="(v, idx) in varJson.variants" :key="idx" class="hover-row">
                   <td>{{ v.pos }}</td><td><span class="base-tag">{{ v.ref }}</span></td><td><span class="base-tag alt">{{ v.alt }}</span></td><td class="small-text">{{ v.info }}</td>
                 </tr>
               </tbody>
             </table>
           </div>
        </div>
      </aside>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, ref, watch, onMounted, onUnmounted, nextTick } from 'vue'
import { useRoute, useRouter } from 'vue-router'

const route = useRoute()
const router = useRouter()
const API_BASE = import.meta.env.VITE_API_BASE || '/api/v1'
const JBROWSE_BASE = import.meta.env.VITE_JBROWSE_URL || 'http://10.2.18.77:7477/jbrowse2/'

// State
const assemblyList = ref<any[]>([])
const assemblyInput = ref('it97')
const searchInput = ref('')
const suggestions = ref<any[]>([])
const showSuggestions = ref(false)
const selectedIndex = ref(-1)
const searchContainer = ref<HTMLElement | null>(null)
const suggestionsBox = ref<HTMLElement | null>(null)
const samplesetInput = ref('all')
const loading = ref(false)
const geneJson = ref<any>(null)
const varJson = ref<any>(null)
let debounceTimer: any = null

onMounted(async () => {
  document.addEventListener('click', handleClickOutside)
  try {
    const res = await fetch(`${API_BASE}/assemblies`)
    if (res.ok) assemblyList.value = await res.json()
  } catch (e) {}
})
onUnmounted(() => document.removeEventListener('click', handleClickOutside))

const currentAssemblyName = computed(() => {
  const found = assemblyList.value.find(a => a.id === assemblyInput.value)
  return found ? found.name : assemblyInput.value
})

const jbrowseSrc = computed(() => {
  const loc = geneJson.value?.location
  if (!loc) return ''
  const s = Math.max(1, Number(loc.start) - 2000)
  const e = Number(loc.end) + 2000
  
  const currentAsm = assemblyList.value.find(a => a.id === assemblyInput.value)
  const asmName = currentAsm ? currentAsm.name : 'vigun.IT97K-499-35.gnm1'

  const p = new URLSearchParams()
  p.set('assembly', asmName)
  p.set('loc', `${loc.seqid}:${s}..${e}`)
  
  if (assemblyInput.value === 'it97') {
    p.set('tracks', `vigun.IT97K-499-35.gnm1.ann2.FD7K.gene_models_main.gff3,cowpea_YSD20_vs_SRR22136228`)
  }
  return `${JBROWSE_BASE}?${p.toString()}`
})

// Search
function handleInput() {
  const q = searchInput.value.trim()
  if (q.length < 2) { suggestions.value = []; return }
  
  clearTimeout(debounceTimer)
  debounceTimer = setTimeout(async () => {
    try {
      const res = await fetch(`${API_BASE}/search?q=${encodeURIComponent(q)}&assembly=${assemblyInput.value}`)
      if (res.ok) {
        const data = await res.json()
        suggestions.value = data.results || []
        showSuggestions.value = true 
        selectedIndex.value = -1
      }
    } catch (e) {}
  }, 300)
}

function handleFocus() {
  if (suggestions.value.length > 0) showSuggestions.value = true
}

function handleAssemblyChange() {
  searchInput.value = ''
  geneJson.value = null
  varJson.value = null
  suggestions.value = []
  router.push({ path: '/' }) 
}

function fillExample(asm: string, gene: string) {
  assemblyInput.value = asm
  searchInput.value = gene
  reloadRoute()
}

function selectResult(item: any) {
  showSuggestions.value = false
  const targetId = item.id || item.gene_id
  const targetAsm = item.assembly || assemblyInput.value 
  
  searchInput.value = targetId
  assemblyInput.value = targetAsm 
  
  router.push({ 
    path: `/gene/${targetAsm}/${targetId}`, 
    query: { sampleset: samplesetInput.value } 
  })
}

function onArrowDown() {
  if (!showSuggestions.value) return
  if (selectedIndex.value < suggestions.value.length - 1) {
    selectedIndex.value++
    scrollToItem()
  }
}
function onArrowUp() {
  if (!showSuggestions.value) return
  if (selectedIndex.value > 0) {
    selectedIndex.value--
    scrollToItem()
  }
}
function onEnter() {
  if (showSuggestions.value && selectedIndex.value >= 0) {
    selectResult(suggestions.value[selectedIndex.value])
  } else if (showSuggestions.value && suggestions.value.length > 0) {
    selectResult(suggestions.value[0])
  } else {
    reloadRoute()
  }
}
function scrollToItem() {
  nextTick(() => {
    const box = suggestionsBox.value
    const activeItem = box?.querySelector('.suggestion-item.active')
    if (activeItem && box) activeItem.scrollIntoView({ block: 'nearest' })
  })
}

function reloadRoute() {
  if (!searchInput.value) return
  router.push({ 
    path: `/gene/${assemblyInput.value}/${searchInput.value}`, 
    query: { sampleset: samplesetInput.value } 
  })
}

async function downloadFasta() {
  if (!geneJson.value) return
  window.open(`${API_BASE}/a/${assemblyInput.value}/seq/${geneJson.value.gene_id}`, '_blank')
}

// Load Data
async function loadAll() {
  const asm = route.params.assembly as string 
  const geneId = route.params.gene as string 
  
  if (asm) assemblyInput.value = asm

  if (!geneId) { 
    geneJson.value = null; varJson.value = null; loading.value = false; return 
  }

  loading.value = true
  searchInput.value = geneId
  showSuggestions.value = false 
  samplesetInput.value = (route.query.sampleset as string) || 'all'
  geneJson.value = null; varJson.value = null

  try {
    const gRes = await fetch(`${API_BASE}/a/${assemblyInput.value}/gene/${geneId}`)
    if (!gRes.ok) throw new Error('Gene not found')
    geneJson.value = await gRes.json()
    
    // Only fetch variants if assembly is it97
    if (assemblyInput.value === 'it97') {
        const loc = geneJson.value.location
        const s = Math.max(1, loc.start - 2000)
        const e = loc.end + 2000
        const vRes = await fetch(`${API_BASE}/a/${assemblyInput.value}/variants/region?seqid=${loc.seqid}&start=${s}&end=${e}&sampleset=${samplesetInput.value}`)
        varJson.value = await vRes.json()
    } else {
        varJson.value = { count: 0, variants: [] }
    }
  } catch (e) { console.error(e) } finally { loading.value = false }
}

watch(() => route.fullPath, loadAll, { immediate: true })

// UI Logic
const boxHeight = ref(300) 
const startResize = (e: MouseEvent) => {
  e.preventDefault(); const startY = e.clientY; const startH = boxHeight.value
  const onMouseMove = (ev: MouseEvent) => { boxHeight.value = Math.max(150, Math.min(800, startH + (ev.clientY - startY))) }
  const onMouseUp = () => { window.removeEventListener('mousemove', onMouseMove); window.removeEventListener('mouseup', onMouseUp) }
  window.addEventListener('mousemove', onMouseMove); window.addEventListener('mouseup', onMouseUp)
}
function handleClickOutside(event: MouseEvent) {
  if (searchContainer.value && !searchContainer.value.contains(event.target as Node)) showSuggestions.value = false
}
</script>

<style scoped>
/* All CSS styles preserved from previous version */
.page { height: 100vh; padding: 12px; background: #f3f4f6; box-sizing: border-box; font-family: sans-serif; }
.layout { display: grid; grid-template-columns: 1fr 360px; gap: 12px; height: 100%; }
.main, .side { overflow: hidden; display: flex; flex-direction: column; gap: 12px; }
.card { background: #fff; border-radius: 8px; padding: 12px; border: 1px solid #e5e7eb; display: flex; flex-direction: column; box-shadow: 0 1px 2px rgba(0,0,0,0.05); }
.mainCard { height: 100%; padding: 0; position: relative; }
.cardHeader { padding: 10px 15px; border-bottom: 1px solid #eee; display: flex; justify-content: space-between; align-items: center; background: #fafafa; }
.cardTitle { font-weight: 700; font-size: 14px; color: #374151; }
.jbrowseFrame { width: 100%; height: 100%; border: none; }
.empty-state { display: flex; flex-direction: column; align-items: center; justify-content: center; height: 100%; color: #6b7280; }
.empty-icon { font-size: 40px; }
.link { color: #2563eb; cursor: pointer; text-decoration: underline; }

.form-group { margin-bottom: 10px; }
.inp { width: 100%; padding: 8px; border: 1px solid #d1d5db; border-radius: 6px; box-sizing: border-box; background: #fff; }
.btn { width: 100%; padding: 10px; background: #2563eb; color: #fff; border: none; border-radius: 6px; cursor: pointer; }
.btn-outline { width: 100%; padding: 8px; background: #fff; color: #2563eb; border: 1px solid #2563eb; border-radius: 6px; cursor: pointer; font-size: 12px; font-weight: 600; transition: all 0.2s; }
.btn-outline:hover { background: #eff6ff; }

/* Suggestions */
.search-wrapper { position: relative; }
.suggestions-box { 
  position: absolute; top: 100%; left: 0; right: 0; 
  background: #fff; border: 1px solid #ddd; border-radius: 0 0 6px 6px; 
  z-index: 100; box-shadow: 0 8px 16px rgba(0,0,0,0.15);
  display: flex; flex-direction: column;
}
.list-content { flex: 1; overflow-y: auto; }
.suggestion-item { padding: 10px 14px; border-bottom: 1px solid #f3f4f6; cursor: pointer; text-align: left; transition: all 0.1s; border-left: 3px solid transparent; }
.suggestion-item:nth-child(even) { background-color: #f9fafb; }
.suggestion-item:hover, .suggestion-item.active { background-color: #eff6ff; border-left-color: #2563eb; padding-left: 18px; }

.s-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 2px; }
.s-id { font-weight: bold; font-size: 13px; color: #2563eb; }
.s-badge { font-size: 10px; background: #f1f5f9; color: #64748b; padding: 2px 6px; border-radius: 4px; border: 1px solid #e2e8f0; }
.s-desc { font-size: 11px; color: #666; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

.resize-handle { height: 24px; background: #f8fafc; border-top: 1px solid #e2e8f0; cursor: ns-resize; display: flex; justify-content: center; align-items: center; border-radius: 0 0 6px 6px; }
.handle-icon { width: 50px; height: 5px; background: #cbd5e1; border-radius: 3px; }

.list-content::-webkit-scrollbar { width: 6px; }
.list-content::-webkit-scrollbar-thumb { background: #ccc; border-radius: 3px; }

.kv-list { font-size: 13px; line-height: 1.6; }
.kv { display: flex; justify-content: space-between; border-bottom: 1px dashed #f3f4f6; padding: 4px 0; }
.desc-box { font-size: 12px; color: #4b5563; background: #f9fafb; padding: 8px; border-radius: 4px; margin-top: 8px; line-height: 1.4; border-left: 3px solid #3b82f6;}
.table-container { flex: 1; overflow: auto; border: 1px solid #e5e7eb; margin-top: 8px; }
.data-table { width: 100%; font-size: 11px; border-collapse: collapse; }
.data-table th { background: #f8fafc; position: sticky; top: 0; padding: 6px; text-align: left; border-bottom: 1px solid #e2e8f0; }
.data-table td { padding: 6px; border-bottom: 1px solid #f1f5f9; }
.base-tag { width: 16px; display: inline-block; text-align: center; font-weight: bold; }
.base-tag.alt { color: #dc2626; }
.badge { background: #eff6ff; color: #1d4ed8; padding: 1px 6px; border-radius: 99px; font-size: 11px; margin-left: 6px; }
.skeleton-box { background: #f3f4f6; width: 100%; }
.tag { font-size: 10px; padding: 2px 6px; border-radius: 4px; font-weight: bold; }
.loading-tag { background: #fff7ed; color: #c2410c; }
.success-tag { background: #f0fdf4; color: #15803d; }
.info-tag { background: #eff6ff; color: #1e3a8a; }
</style>
