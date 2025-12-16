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
