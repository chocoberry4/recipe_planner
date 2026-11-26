import { addDays, toISODate } from './calendar'

// A session left open and forgotten shouldn't generate an unbounded run of
// planner days.
const MAX_SESSION_DAYS = 60

export function sessionName(session) {
  return session.title || `Bake ${new Date(session.started_at).toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}`
}

export function formatDateTime(iso) {
  return new Date(iso).toLocaleString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })
}

// <input type="datetime-local"> speaks local "YYYY-MM-DDTHH:mm" with no zone;
// the API speaks ISO 8601. These convert between the two in the viewer's zone.
export function toLocalInput(iso) {
  if (!iso) return ''
  const d = new Date(iso)
  const time = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
  return `${toISODate(d)}T${time}`
}

export function fromLocalInput(value) {
  return value ? new Date(value).toISOString() : null
}

export function formatElapsed(startIso, endIso) {
  const end = endIso ? new Date(endIso) : new Date()
  const minutes = Math.max(0, Math.floor((end - new Date(startIso)) / 60000))
  const days = Math.floor(minutes / 1440)
  const hours = Math.floor((minutes % 1440) / 60)
  const parts = []
  if (days) parts.push(`${days} d`)
  if (hours) parts.push(`${hours} hr`)
  if (!days && (minutes % 60 || !parts.length)) parts.push(`${minutes % 60} min`)
  return parts.join(' ')
}

// Every local calendar date a session covers, first to last. A session still
// in progress runs up to today.
export function sessionDates(session, now = new Date()) {
  const start = new Date(session.started_at)
  const end = session.ended_at ? new Date(session.ended_at) : now
  const last = toISODate(end < start ? start : end)

  const dates = [ toISODate(start) ]
  let cursor = start
  while (dates[dates.length - 1] < last && dates.length < MAX_SESSION_DAYS) {
    cursor = addDays(cursor, 1)
    dates.push(toISODate(cursor))
  }
  return dates
}

// Map of "YYYY-MM-DD" -> the sessions on that date, oldest first, each with
// its position in the session ("day 2 of 3"). Used by the planner.
export function groupSessionsByDate(sessions) {
  const byDate = new Map()
  const oldestFirst = [ ...sessions ].sort((a, b) => new Date(a.started_at) - new Date(b.started_at))

  oldestFirst.forEach((session) => {
    const dates = sessionDates(session)
    dates.forEach((date, index) => {
      if (!byDate.has(date)) byDate.set(date, [])
      byDate.get(date).push({
        session,
        dayLabel: dates.length > 1 ? `Day ${index + 1} of ${dates.length}` : null,
        inProgress: !session.ended_at,
      })
    })
  })

  return byDate
}
