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
