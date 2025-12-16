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
