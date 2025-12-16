import { createRouter, createWebHistory } from 'vue-router'
import GenePage from '../pages/GenePage.vue'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    // 1. 首页直接渲染 GenePage (组件内部会处理“无参数显示欢迎页”的逻辑)
    { 
      path: '/', 
      component: GenePage 
    },

    // 2. 兼容不带参数的 /gene 路径，也回首页
    { 
      path: '/gene', 
      redirect: '/' 
    },

    // 3. 核心动态路由
    { 
      path: '/gene/:assembly/:gene', 
      component: GenePage 
    },
  ],
})

export default router
