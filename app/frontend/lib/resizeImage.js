// Shrinks a photo straight off a phone camera (often 5-10MB) to a sensibly
// sized JPEG before upload. If the browser can't decode the file, the
// original is returned and the server's own type/size checks have the final say.
export async function resizeImage(file, maxEdge = 2000) {
  try {
    const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' })
    const scale = Math.min(1, maxEdge / Math.max(bitmap.width, bitmap.height))
    const canvas = document.createElement('canvas')
    canvas.width = Math.round(bitmap.width * scale)
    canvas.height = Math.round(bitmap.height * scale)
    canvas.getContext('2d').drawImage(bitmap, 0, 0, canvas.width, canvas.height)
    bitmap.close()

    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85))
    return blob ? new File([ blob ], 'dough.jpg', { type: 'image/jpeg' }) : file
  } catch {
    return file
  }
}
