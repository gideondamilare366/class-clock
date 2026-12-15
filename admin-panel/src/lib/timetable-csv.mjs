const LEVELS = new Set(["100", "200", "300", "400", "500", "600"]);
const DAY_CODES = new Map([
  ["sunday", 0], ["monday", 1], ["tuesday", 2], ["wednesday", 3],
  ["thursday", 4], ["friday", 5], ["saturday", 6],
]);

function readCsv(source) {
  const rows = [];
  let row = [];
  let field = "";
  let quoted = false;
  let afterQuote = false;
  for (let index = 0; index < source.length; index += 1) {
    const char = source[index];
    if (quoted) {
      if (char === '"' && source[index + 1] === '"') {
        field += '"';
        index += 1;
      } else if (char === '"') {
        quoted = false;
        afterQuote = true;
      } else {
        field += char;
      }
      continue;
    }
    if (afterQuote) {
      if (char === ",") {
        row.push(field);
        field = "";
        afterQuote = false;
      } else if (char === "\n" || char === "\r") {
        if (char === "\r" && source[index + 1] === "\n") index += 1;
        row.push(field);
        if (row.some((cell) => cell.trim() !== "")) rows.push(row);
        row = [];
        field = "";
        afterQuote = false;
      } else {
        throw new Error("Unexpected characters after a closing CSV quote.");
      }
    } else if (char === '"' && field.length === 0) {
      quoted = true;
    } else if (char === ",") {
      row.push(field);
      field = "";
    } else if (char === "\n" || char === "\r") {
      if (char === "\r" && source[index + 1] === "\n") index += 1;
      row.push(field);
      if (row.some((cell) => cell.trim() !== "")) rows.push(row);
      row = [];
      field = "";
    } else if (char === '"') {
      throw new Error("A quote appears inside an unquoted CSV field.");
    } else {
      field += char;
    }
  }
  if (quoted) throw new Error("The CSV file contains an unclosed quoted field.");
  row.push(field);
  if (row.some((cell) => cell.trim() !== "")) rows.push(row);
  return rows;
}

function parseDay(value, rowNumber) {
  const normalized = value.trim().toLowerCase();
  if (DAY_CODES.has(normalized)) return DAY_CODES.get(normalized);
  if (/^[0-6]$/.test(normalized)) return Number(normalized);
  throw new Error(`Row ${rowNumber}: day_of_week must be Monday–Sunday or 1–6/0.`);
}

export function parseTimetableCsv(input) {
  if (typeof input !== "string" || input.trim() === "") {
    return { ok: false, error: "The CSV file is empty." };
  }
  if (input.length > 96 * 1024) {
    return { ok: false, error: "The CSV file exceeds the 96 KB import limit." };
  }

  try {
    const rows = readCsv(input.replace(/^\uFEFF/, ""));
    if (rows.length < 2) throw new Error("Add a header row and at least one timetable entry.");
    if (rows.length - 1 > 200) throw new Error("A timetable import can contain at most 200 entries.");

    const headers = rows[0].map((header) => header.trim().toLowerCase());
    if (new Set(headers).size !== headers.length) throw new Error("The CSV contains duplicate column names.");
    const required = ["course_code", "course_title", "academic_level", "day_of_week", "starts_at", "ends_at", "venue"];
    const missing = required.filter((header) => !headers.includes(header));
    if (missing.length) throw new Error(`Missing required columns: ${missing.join(", ")}.`);
    const allowed = new Set([...required, "lecturer_name"]);
    const unknown = headers.filter((header) => !allowed.has(header));
    if (unknown.length) throw new Error(`Unsupported columns: ${unknown.join(", ")}.`);

    const entries = rows.slice(1).map((cells, index) => {
      const rowNumber = index + 2;
      if (cells.length !== headers.length) {
        throw new Error(`Row ${rowNumber}: expected ${headers.length} columns but found ${cells.length}.`);
      }
      const values = Object.fromEntries(headers.map((header, cellIndex) => [header, cells[cellIndex].trim()]));
      const courseCode = values.course_code.toUpperCase();
      const courseTitle = values.course_title;
      const academicLevel = values.academic_level;
      const startsAt = values.starts_at;
      const endsAt = values.ends_at;
      if (courseCode.length < 2 || courseCode.length > 24) throw new Error(`Row ${rowNumber}: course_code must be 2–24 characters.`);
      if (courseTitle.length < 2 || courseTitle.length > 160) throw new Error(`Row ${rowNumber}: course_title must be 2–160 characters.`);
      if (!LEVELS.has(academicLevel)) throw new Error(`Row ${rowNumber}: academic_level must be 100, 200, 300, 400, 500 or 600.`);
      if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(startsAt) || !/^([01]\d|2[0-3]):[0-5]\d$/.test(endsAt) || startsAt >= endsAt) {
        throw new Error(`Row ${rowNumber}: provide valid 24-hour start/end times, with end after start.`);
      }
      if (values.venue.length > 120 || (values.lecturer_name ?? "").length > 120) {
        throw new Error(`Row ${rowNumber}: venue and lecturer_name are limited to 120 characters.`);
      }
      const dayOfWeek = parseDay(values.day_of_week, rowNumber);
      return {
        course_code: courseCode,
        course_title: courseTitle,
        academic_level: academicLevel,
        day_of_week: dayOfWeek,
        starts_at: startsAt,
        ends_at: endsAt,
        venue: values.venue,
        lecturer_name: values.lecturer_name ?? "",
      };
    });

    return { ok: true, entries };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "The CSV file could not be read." };
  }
}


export function parseCourseCatalogueCsv(input) {
  if (typeof input !== "string" || input.trim() === "") return { ok: false, error: "The course catalogue CSV is empty." };
  if (input.length > 96 * 1024) return { ok: false, error: "The course catalogue exceeds the 96 KB limit." };
  try {
    const rows = readCsv(input.replace(/^\uFEFF/, ""));
    if (rows.length < 2 || rows.length - 1 > 200) throw new Error("The course catalogue must contain 1–200 course rows.");
    const headers = rows[0].map((header) => header.trim().toLowerCase());
    if (new Set(headers).size !== headers.length) throw new Error("The course catalogue contains duplicate columns.");
    const required = ["course_code", "course_title", "academic_level"];
    const missing = required.filter((header) => !headers.includes(header));
    if (missing.length) throw new Error(`Course catalogue is missing: ${missing.join(", ")}.`);
    const allowed = new Set([...required, "schedule_code"]);
    const unknown = headers.filter((header) => !allowed.has(header));
    if (unknown.length) throw new Error(`Unsupported course catalogue columns: ${unknown.join(", ")}.`);
    const seen = new Set();
    const seenScheduleCodes = new Set();
    const entries = rows.slice(1).map((cells, index) => {
      const rowNumber = index + 2;
      if (cells.length !== headers.length) throw new Error(`Course row ${rowNumber}: column count does not match the header.`);
      const values = Object.fromEntries(headers.map((header, cellIndex) => [header, cells[cellIndex].trim()]));
      const courseCode = values.course_code.toUpperCase();
      const scheduleCode = (values.schedule_code || values.course_code).toUpperCase();
      if (courseCode.length < 2 || courseCode.length > 24 || values.course_title.length < 2 || values.course_title.length > 160) {
        throw new Error(`Course row ${rowNumber}: provide a valid course code and title.`);
      }
      if (!LEVELS.has(values.academic_level)) throw new Error(`Course row ${rowNumber}: academic_level must be 100, 200, 300, 400, 500 or 600.`);
      if (scheduleCode.length < 2 || scheduleCode.length > 40) throw new Error(`Course row ${rowNumber}: schedule_code must be 2–40 characters.`);
      const key = courseCode.replace(/\s+/g, "");
      if (seen.has(key)) throw new Error(`Course row ${rowNumber}: duplicate course code ${courseCode}.`);
      const scheduleKey = scheduleCode.replace(/\s+/g, "");
      if (seenScheduleCodes.has(scheduleKey)) throw new Error(`Course row ${rowNumber}: schedule_code ${scheduleCode} maps to more than one course.`);
      seen.add(key);
      seenScheduleCodes.add(scheduleKey);
      return { course_code: courseCode, course_title: values.course_title, academic_level: values.academic_level, schedule_code: scheduleCode };
    });
    return { ok: true, courses: entries };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "The course catalogue could not be read." };
  }
}

export function parseMasterScheduleCsv(input) {
  if (typeof input !== "string" || input.trim() === "") return { ok: false, error: "The master timetable CSV is empty." };
  if (input.length > 96 * 1024) return { ok: false, error: "The master timetable exceeds the 96 KB limit." };
  try {
    const rows = readCsv(input.replace(/^\uFEFF/, ""));
    if (rows.length < 2 || rows.length - 1 > 200) throw new Error("The master timetable must contain 1–200 schedule rows.");
    const headers = rows[0].map((header) => header.trim().toLowerCase());
    if (new Set(headers).size !== headers.length) throw new Error("The master timetable contains duplicate columns.");
    const required = ["course_code", "day_of_week", "starts_at", "ends_at", "venue"];
    const missing = required.filter((header) => !headers.includes(header));
    if (missing.length) throw new Error(`Master timetable is missing: ${missing.join(", ")}.`);
    const allowed = new Set([...required, "lecturer_name"]);
    const unknown = headers.filter((header) => !allowed.has(header));
    if (unknown.length) throw new Error(`Unsupported master timetable columns: ${unknown.join(", ")}.`);
    const entries = rows.slice(1).map((cells, index) => {
      const rowNumber = index + 2;
      if (cells.length !== headers.length) throw new Error(`Schedule row ${rowNumber}: column count does not match the header.`);
      const values = Object.fromEntries(headers.map((header, cellIndex) => [header, cells[cellIndex].trim()]));
      const courseCode = values.course_code.toUpperCase();
      if (courseCode.length < 2 || courseCode.length > 40) throw new Error(`Schedule row ${rowNumber}: invalid course_code.`);
      if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(values.starts_at) || !/^([01]\d|2[0-3]):[0-5]\d$/.test(values.ends_at) || values.starts_at >= values.ends_at) {
        throw new Error(`Schedule row ${rowNumber}: invalid 24-hour start/end time.`);
      }
      if (values.venue.length > 120 || (values.lecturer_name ?? "").length > 120) throw new Error(`Schedule row ${rowNumber}: venue/lecturer exceeds 120 characters.`);
      return {
        course_code: courseCode,
        day_of_week: parseDay(values.day_of_week, rowNumber),
        starts_at: values.starts_at,
        ends_at: values.ends_at,
        venue: values.venue,
        lecturer_name: values.lecturer_name ?? "",
      };
    });
    return { ok: true, schedule: entries };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "The master timetable could not be read." };
  }
}

export function matchCourseCatalogueToSchedule(courses, schedule) {
  const scheduleByCode = new Map();
  for (const item of schedule) {
    const key = item.course_code.toUpperCase().replace(/\s+/g, "").trim();
    const rows = scheduleByCode.get(key) ?? [];
    rows.push(item);
    scheduleByCode.set(key, rows);
  }
  const matchedScheduleCodes = new Set();
  const entries = [];
  const coursesWithoutSchedule = [];
  for (const course of courses) {
    const key = course.schedule_code.toUpperCase().replace(/\s+/g, "").trim();
    const rows = scheduleByCode.get(key) ?? [];
    if (!rows.length) {
      coursesWithoutSchedule.push(course.course_code);
      continue;
    }
    matchedScheduleCodes.add(key);
    for (const row of rows) {
      entries.push({
        course_code: course.course_code,
        course_title: course.course_title,
        academic_level: course.academic_level,
        day_of_week: row.day_of_week,
        starts_at: row.starts_at,
        ends_at: row.ends_at,
        venue: row.venue,
        lecturer_name: row.lecturer_name,
      });
    }
  }
  const scheduleCodesNotInCatalogue = [...scheduleByCode.entries()]
    .filter(([key]) => !matchedScheduleCodes.has(key))
    .map(([, rows]) => rows[0].course_code);
  return { entries, coursesWithoutSchedule, scheduleCodesNotInCatalogue };
}
