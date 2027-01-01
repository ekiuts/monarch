// calendarModel.js
// Pure date helpers for the in-shell calendar popup. Kept in a plain JS
// file so the grid math (month offsets, leap years, adjacent-month cells)
// can be unit-tested without a Wayland session.

// Move a (year, month) pair by `delta` months. month is 0-based (JS Date).
function addMonths(year, month, delta) {
  var d = new Date(year, month + delta, 1);
  return { year: d.getFullYear(), month: d.getMonth() };
}

// Build the cells for a month grid.
//   firstDayOfWeek: 0 = Sunday .. 6 = Saturday (matches Date.getDay()).
//   today: optional Date used to flag the current day.
// Returns an array of { year, month, day, inMonth, isToday }. The length
// is a multiple of 7 (4-6 weeks depending on the month/offset).
function monthCells(year, month, firstDayOfWeek, today) {
  var startDow = ((firstDayOfWeek % 7) + 7) % 7;
  var first = new Date(year, month, 1);
  var offset = (first.getDay() - startDow + 7) % 7;
  var daysInMonth = new Date(year, month + 1, 0).getDate();
  var count = Math.ceil((offset + daysInMonth) / 7) * 7;
  var todayStart = today
    ? new Date(today.getFullYear(), today.getMonth(), today.getDate())
    : null;
  var cells = [];
  for (var i = 0; i < count; i++) {
    var d = new Date(year, month, 1 - offset + i);
    cells.push({
      year: d.getFullYear(),
      month: d.getMonth(),
      day: d.getDate(),
      inMonth: d.getFullYear() === year && d.getMonth() === month,
      isToday: !!todayStart && d.getTime() === todayStart.getTime(),
    });
  }
  return cells;
}

// True when both Dates fall on the same local calendar day.
function isSameDay(a, b) {
  if (!a || !b) return false;
  return (
    a.getFullYear() === b.getFullYear() &&
    a.getMonth() === b.getMonth() &&
    a.getDate() === b.getDate()
  );
}

if (typeof module !== "undefined") {
  module.exports = {
    addMonths: addMonths,
    monthCells: monthCells,
    isSameDay: isSameDay,
  };
}
