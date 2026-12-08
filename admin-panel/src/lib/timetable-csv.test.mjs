import test from "node:test";
import assert from "node:assert/strict";
import { parseTimetableCsv, parseCourseCatalogueCsv, parseMasterScheduleCsv, matchCourseCatalogueToSchedule } from "./timetable-csv.mjs";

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

test("rejects trailing characters after a quoted CSV field", () => {
  const result = parseTimetableCsv([
    "course_code,course_title,academic_level,day_of_week,starts_at,ends_at,venue",
    'CSC201,"Data Structures"x,200,Monday,10:00,11:00,Hall 2',
  ].join("\\n"));
  assert.equal(result.ok, false);
  assert.match(result.error, /after a closing CSV quote/);
});

test("matches a department course catalogue to a university master timetable", () => {
  const catalogue = parseCourseCatalogueCsv([
    "course_code,course_title,academic_level,schedule_code",
    "FUI-CSC 215,Computer Science Foundations,200,FUADSI CSC 215",
    "COS 201,Computer Programming,200,",
  ].join("\n"));
  const master = parseMasterScheduleCsv([
    "course_code,day_of_week,starts_at,ends_at,venue,lecturer_name",
    "FUADSI CSC 215,Thursday,10:00,11:00,Hall 3,",
    "COS201,Monday,10:00,11:00,Hall 2,",
    "BIO 101,Tuesday,08:00,09:00,Hall 1,",
  ].join("\n"));
  assert.equal(catalogue.ok, true);
  assert.equal(master.ok, true);
  const matched = matchCourseCatalogueToSchedule(catalogue.courses, master.schedule);
  assert.equal(matched.entries.length, 2);
  assert.equal(matched.entries[0].course_code, "FUI-CSC 215");
  assert.equal(matched.entries[0].day_of_week, 4);
  assert.deepEqual(matched.coursesWithoutSchedule, []);
  assert.deepEqual(matched.scheduleCodesNotInCatalogue, ["BIO 101"]);
});

test("reports missing course schedule rows and rejects ambiguous aliases", () => {
  const catalogue = parseCourseCatalogueCsv([
    "course_code,course_title,academic_level,schedule_code",
    "CSC 201,Algorithms,200,CSC201",
    "CSC 202,Data Structures,200,CSC202",
  ].join("\n"));
  const master = parseMasterScheduleCsv([
    "course_code,day_of_week,starts_at,ends_at,venue",
    "CSC201,Monday,08:00,09:00,Hall 1",
  ].join("\n"));
  assert.equal(catalogue.ok, true);
  assert.equal(master.ok, true);
  const matched = matchCourseCatalogueToSchedule(catalogue.courses, master.schedule);
  assert.deepEqual(matched.coursesWithoutSchedule, ["CSC 202"]);
  const ambiguous = parseCourseCatalogueCsv([
    "course_code,course_title,academic_level,schedule_code",
    "CSC 201,Algorithms,200,CSC",
    "CSC 202,Data Structures,200,CSC",
  ].join("\n"));
  assert.equal(ambiguous.ok, false);
  assert.match(ambiguous.error, /more than one course/);
});
