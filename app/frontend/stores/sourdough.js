import { defineStore } from 'pinia'
import { csrfToken } from '../lib/csrf'

const BASE = '/api/v1/sourdough_sessions'

// One request shape for every journal call. `body` may be a plain object
// (sent as JSON) or FormData (the browser sets its own multipart header).
async function request(url, method = 'GET', body = undefined) {
  const headers = { 'X-CSRF-Token': csrfToken() }
  const isForm = body instanceof FormData
  if (body && !isForm) headers['Content-Type'] = 'application/json'

  try {
    const response = await fetch(url, {
      method,
      credentials: 'include',
      headers,
      body: body && !isForm ? JSON.stringify(body) : body,
    })
    const data = response.status === 204 ? null : await response.json().catch(() => ({}))

    if (response.ok) return { ok: true, data }
    return { ok: false, errors: data?.errors || [ data?.error || 'Something went wrong' ] }
  } catch {
    return { ok: false, errors: [ 'Network error - please try again.' ] }
  }
}

// Entries are sent as multipart only when there's a photo to go with them.
function entryBody({ image, ...attributes }) {
  if (!image) return { sourdough_entry: attributes }

  const form = new FormData()
  for (const [ key, value ] of Object.entries({ ...attributes, image })) {
    form.append(`sourdough_entry[${key}]`, value)
  }
  return form
}

export const useSourdoughStore = defineStore('sourdough', {
  state: () => ({
    sessions: [],
    current: null,
  }),
  actions: {
    async fetchAll() {
      const result = await request(BASE)
      if (result.ok) this.sessions = result.data
      return result
    },

    async fetch(id) {
      this.current = null
      return this.apply(await request(`${BASE}/${id}`))
    },

    async start() {
      return this.apply(await request(BASE, 'POST', {}))
    },

    async update(id, attributes) {
      return this.apply(await request(`${BASE}/${id}`, 'PATCH', { sourdough_session: attributes }))
    },

    async destroy(id) {
      const result = await request(`${BASE}/${id}`, 'DELETE')
      if (result.ok) {
        this.sessions = this.sessions.filter((s) => s.id !== Number(id))
        this.current = null
      }
      return result
    },

    async addEntry(id, attributes) {
      return this.apply(await request(`${BASE}/${id}/entries`, 'POST', entryBody(attributes)))
    },

    async updateEntry(id, entryId, attributes) {
      return this.apply(await request(`${BASE}/${id}/entries/${entryId}`, 'PATCH', entryBody(attributes)))
    },

    async removeEntry(id, entryId) {
      return this.apply(await request(`${BASE}/${id}/entries/${entryId}`, 'DELETE'))
    },

    async addIngredient(id, attributes) {
      return this.apply(await request(`${BASE}/${id}/ingredients`, 'POST', { sourdough_ingredient: attributes }))
    },

    async updateIngredient(id, ingredientId, attributes) {
      return this.apply(await request(`${BASE}/${id}/ingredients/${ingredientId}`, 'PATCH', { sourdough_ingredient: attributes }))
    },

    async removeIngredient(id, ingredientId) {
      return this.apply(await request(`${BASE}/${id}/ingredients/${ingredientId}`, 'DELETE'))
    },

    async uploadImage(id, file) {
      const form = new FormData()
      form.append('image', file)
      return this.apply(await request(`${BASE}/${id}/image`, 'POST', form))
    },

    async removeImage(id) {
      return this.apply(await request(`${BASE}/${id}/image`, 'DELETE'))
    },

    // Every session-returning call hands back the whole session.
    apply(result) {
      if (result.ok) {
        this.current = result.data
        const index = this.sessions.findIndex((s) => s.id === result.data.id)
        if (index !== -1) this.sessions[index] = result.data
        else this.sessions.unshift(result.data)
      }
      return result
    },
  },
})
