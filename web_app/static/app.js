// AUI Clubs & Events - Admin Panel: small browser-side helpers.
// The pages work without this file; it only makes them quicker to use.
//   1. sort any table by clicking a column header
//   2. filter the rows of long tables as you type
//   3. check that an end date/time comes after the start before a search is sent
//   4. ask for confirmation before approving or rejecting a request

"use strict";

// Rows that hold data (skip the header row and "No results" rows that span all columns).
function dataRows(table) {
  return Array.from(table.rows).slice(1).filter(function (row) {
    return !(row.cells.length === 1 && row.cells[0].colSpan > 1);
  });
}

// ---------------------------------------------------------------- 1. sorting
function cellValue(row, index) {
  var cell = row.cells[index];
  return cell ? cell.textContent.trim() : "";
}

function compareValues(a, b) {
  var numA = parseFloat(a), numB = parseFloat(b);
  var isNumber = /^-?\d+(\.\d+)?$/;
  if (isNumber.test(a) && isNumber.test(b)) return numA - numB;   // numbers: 2 before 10
  return a.localeCompare(b, undefined, { sensitivity: "base" });  // text and ISO dates
}

function makeSortable(table) {
  var header = table.rows[0];
  if (!header || dataRows(table).length < 2) return;
  Array.from(header.cells).forEach(function (th, index) {
    th.classList.add("sortable");
    th.title = "Click to sort";
    th.addEventListener("click", function () {
      var ascending = th.dataset.sort !== "asc";
      Array.from(header.cells).forEach(function (other) { delete other.dataset.sort; });
      th.dataset.sort = ascending ? "asc" : "desc";
      var rows = dataRows(table);
      rows.sort(function (r1, r2) {
        var result = compareValues(cellValue(r1, index), cellValue(r2, index));
        return ascending ? result : -result;
      });
      var body = rows[0].parentNode;
      rows.forEach(function (row) { body.appendChild(row); });
    });
  });
}

// ---------------------------------------------------------------- 2. filtering
function addFilter(table) {
  var rows = dataRows(table);
  if (rows.length < 6) return;                      // only for longer tables

  var box = document.createElement("div");
  box.className = "table-filter";
  var input = document.createElement("input");
  input.type = "search";
  input.placeholder = "Filter these rows...";
  var count = document.createElement("span");
  count.className = "muted";
  box.appendChild(input);
  box.appendChild(count);
  table.parentNode.insertBefore(box, table);

  function update() {
    var words = input.value.toLowerCase().split(/\s+/).filter(Boolean);
    var shown = 0;
    rows.forEach(function (row) {
      var text = row.textContent.toLowerCase();
      var match = words.every(function (w) { return text.indexOf(w) !== -1; });
      row.style.display = match ? "" : "none";
      if (match) shown++;
    });
    count.textContent = shown + " of " + rows.length + " rows";
  }
  input.addEventListener("input", update);
  update();
}

// ---------------------------------------------------------------- 3. date checks
function showFormError(form, message) {
  var box = form.parentNode.querySelector(".js-error");
  if (!box) {
    box = document.createElement("div");
    box.className = "flash error js-error";
    form.parentNode.insertBefore(box, form.nextSibling);
  }
  box.textContent = message;
}

function checkDateRange(form, startName, endName, sameIsOk) {
  var start = form.elements[startName], end = form.elements[endName];
  if (!start || !end) return;
  form.addEventListener("submit", function (event) {
    var error = form.parentNode.querySelector(".js-error");
    if (error) error.remove();
    if (start.value && end.value) {
      var bad = sameIsOk ? end.value < start.value : end.value <= start.value;
      if (bad) {
        event.preventDefault();
        showFormError(form, "The end must be " + (sameIsOk ? "on or after" : "after") + " the start.");
        end.focus();
      }
    }
  });
}

// ---------------------------------------------------------------- 4. review confirmation
function confirmReviews() {
  document.querySelectorAll("form[action*='/review']").forEach(function (form) {
    form.addEventListener("submit", function (event) {
      var button = event.submitter;
      if (!button) return;
      var row = form.closest("tr");
      var id = row ? row.cells[0].textContent.trim() : "";
      var eventName = row ? row.cells[1].textContent.trim() : "";
      var action = button.value === "APPROVED" ? "Approve" : "Reject";
      if (!window.confirm(action + " request " + id + " for " + eventName + "?")) {
        event.preventDefault();
      }
    });
  });
}

document.addEventListener("DOMContentLoaded", function () {
  document.querySelectorAll("main table").forEach(function (table) {
    makeSortable(table);
    addFilter(table);
  });
  document.querySelectorAll("form.search").forEach(function (form) {
    checkDateRange(form, "start", "end", false);   // availability: a period needs some length
    checkDateRange(form, "from", "to", true);      // events: from and to may be the same day
  });
  confirmReviews();
});
