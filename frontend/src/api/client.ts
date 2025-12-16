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
