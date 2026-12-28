const weekDays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']

// Anchor the grid on Monday. Date handles the short months and year changes.
function getCalendarLayout(month) {
    const start = 1 - (month.getDay() + 6) % 7
    return Array.from({ length: 42 }, (_, i) =>
        new Date(month.getFullYear(), month.getMonth(), start + i))
}
