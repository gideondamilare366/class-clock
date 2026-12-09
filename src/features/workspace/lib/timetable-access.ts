export type StudentAcademicScope = {
  departmentId: string | null;
  academicLevel: string | null;
};

export type TimetableClassScope = {
  department_id: string | null;
  academic_level: string | null;
};

/** Fail closed unless a class matches both trusted membership dimensions. */
export function isClassInStudentScope(
  classRecord: TimetableClassScope,
  membership: StudentAcademicScope,
): boolean {
  return Boolean(
    membership.departmentId &&
    membership.academicLevel &&
    classRecord.department_id === membership.departmentId &&
    classRecord.academic_level === membership.academicLevel
  );
}
