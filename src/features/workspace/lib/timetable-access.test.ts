import { describe, expect, it } from "vitest";
import { isClassInStudentScope } from "./timetable-access";

const membership = { departmentId: "computer-science", academicLevel: "200" };

describe("isClassInStudentScope", () => {
  it("allows a class in the student's exact department and level", () => {
    expect(isClassInStudentScope({ department_id: "computer-science", academic_level: "200" }, membership)).toBe(true);
  });

  it("rejects a same-level class belonging to another department", () => {
    expect(isClassInStudentScope({ department_id: "mathematics", academic_level: "200" }, membership)).toBe(false);
  });

  it("rejects a different academic level in the same department", () => {
    expect(isClassInStudentScope({ department_id: "computer-science", academic_level: "300" }, membership)).toBe(false);
  });

  it("fails closed for missing class scope", () => {
    expect(isClassInStudentScope({ department_id: null, academic_level: "200" }, membership)).toBe(false);
    expect(isClassInStudentScope({ department_id: "computer-science", academic_level: null }, membership)).toBe(false);
  });
});
