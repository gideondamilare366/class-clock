import test from "node:test";
import assert from "node:assert/strict";
import { parseTimetableCsv } from "./timetable-csv.mjs";

test("parses timetable rows and normalizes course codes and weekdays", () => {
  const result = parseTimetableCsv([
    "course_code,course_title,academic_level,day_of_week,starts_at,ends_at,venue,lecturer_name",
    '"cos 201","Computer Programming, I",200,Monday,10:00,11:00,Hall 2,',
  ].join("\n"));
  assert.equal(result.ok, true);
  assert.deepEqual(result.entries[0], {
    course_code: "COS 201",
    course_title: "Computer Programming, I",
    academic_level: "200",
    day_of_week: 1,
    starts_at: "10:00",
    ends_at: "11:00",
    venue: "Hall 2",
    lecturer_name: "",
  });
});

test("rejects missing headers and malformed rows", () => {
  assert.match(parseTimetableCsv("course_code,course_title\nCOS201,Intro").error, /Missing required columns/);
  assert.match(parseTimetableCsv("course_code,course_title,academic_level,day_of_week,starts_at,ends_at,venue\nCSC201,Data,200,Monday,12:00,11:00,Hall 2").error, /valid 24-hour/);
});

test("rejects unsupported levels, duplicate headers and excessive rows", () => {
  const header = "course_code,course_title,academic_level,day_of_week,starts_at,ends_at,venue";
  assert.match(parseTimetableCsv(`${header}\nCSC201,Data,700,Monday,10:00,11:00,Hall 2`).error, /academic_level/);
  assert.match(parseTimetableCsv("course_code,course_code,academic_level,day_of_week,starts_at,ends_at,venue\nCSC201,CSC201,200,Monday,10:00,11:00,Hall 2").error, /duplicate/);
  const rows = [header, ...Array.from({ length: 201 }, () => "CSC201,Data,200,Monday,10:00,11:00,Hall 2")];
  assert.match(parseTimetableCsv(rows.join("\n")).error, /at most 200/);
});

test("rejects broken CSV quoting", () => {
  assert.match(parseTimetableCsv('course_code,course_title,academic_level,day_of_week,starts_at,ends_at,venue\nCSC201,"Data,200,Monday,10:00,11:00,Hall 2').error, /unclosed quoted/);
});
