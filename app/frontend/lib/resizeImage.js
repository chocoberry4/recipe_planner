// Shrinks a photo straight off a phone or tablet camera (often 5-10MB) to a
// sensibly sized JPEG before upload.
//
// The bytes are copied into memory first, so nothing later depends on the
// temporary file a camera hands over still being there. Rejects if the photo
// can't be read at all. If it can be read but not resized, the original is
// returned and the server's own type/size checks have the final say.
export async function resizeImage(file, maxEdge = 2000) {
  const bytes = await file.arrayBuffer()
  if (!bytes.byteLength) throw new Error('The photo was empty')
  const original = new File([ bytes ], file.name || 'photo.jpg', { type: file.type })

  try {
    return await withTimeout(toJpeg(original, maxEdge), 15000)
  } catch {
    return original
  }
}

// Decodes through an <img>, which applies the photo's rotation by itself and is
// better supported on iOS Safari than createImageBitmap's options.
async function toJpeg(file, maxEdge) {
  const url = URL.createObjectURL(file)
  try {
    const image = new Image()
    await new Promise((resolve, reject) => {
      image.onload = resolve
      image.onerror = reject
      image.src = url
    })

    const scale = Math.min(1, maxEdge / Math.max(image.naturalWidth, image.naturalHeight))
    const canvas = document.createElement('canvas')
    canvas.width = Math.round(image.naturalWidth * scale)
    canvas.height = Math.round(image.naturalHeight * scale)
    canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height)

    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85))
    if (!blob) throw new Error('Could not encode the photo')
    return new File([ blob ], 'dough.jpg', { type: 'image/jpeg' })
  } finally {
    URL.revokeObjectURL(url)
  }
}

// A decode that never settles would otherwise leave "Uploading..." up forever.
function withTimeout(promise, milliseconds) {
  let timer
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error('Timed out')), milliseconds)
  })
  return Promise.race([ promise, timeout ]).finally(() => clearTimeout(timer))
}
