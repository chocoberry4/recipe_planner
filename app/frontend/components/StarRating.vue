<!-- A rating out of 5. Tapping the current rating again clears it. With
     `readonly` it's a small display of an existing rating. -->
<template>
  <component
    :is="readonly ? 'span' : 'div'"
    class="flex items-center"
    :role="readonly ? 'img' : 'group'"
    :aria-label="readonly ? `Rated ${modelValue} out of 5` : 'Rating out of 5'"
  >
    <component
      :is="readonly ? 'span' : 'button'"
      v-for="star in 5"
      :key="star"
      :type="readonly ? undefined : 'button'"
      :aria-label="readonly ? undefined : `${star} out of 5`"
      :aria-pressed="readonly ? undefined : modelValue === star"
      :class="[
        filled(star) ? 'text-accent' : 'text-ink/25',
        readonly ? '' : 'flex h-11 w-11 cursor-pointer items-center justify-center rounded-full hover:bg-accent/10',
      ]"
      @click="choose(star)"
    >
      <svg
        viewBox="0 0 24 24"
        :class="readonly ? 'h-4 w-4' : 'h-8 w-8'"
        :fill="filled(star) ? 'currentColor' : 'none'"
        stroke="currentColor"
        stroke-width="1.5"
        stroke-linejoin="round"
        aria-hidden="true"
      >
        <path d="M12 3l2.7 5.6 6.1.8-4.5 4.2 1.1 6.1L12 16.8l-5.4 2.9 1.1-6.1-4.5-4.2 6.1-.8z" />
      </svg>
    </component>
  </component>
</template>

<script setup>
const props = defineProps({
  modelValue: { type: Number, default: null },
  readonly: { type: Boolean, default: false },
})
const emit = defineEmits([ 'update:modelValue' ])

function filled(star) {
  return star <= (props.modelValue || 0)
}

function choose(star) {
  if (!props.readonly) emit('update:modelValue', star === props.modelValue ? null : star)
}
</script>
