export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.1"
  }
  public: {
    Tables: {
      academic_sessions: {
        Row: {
          created_at: string
          ends_on: string | null
          id: string
          institution_id: string
          is_current: boolean
          name: string
          starts_on: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          ends_on?: string | null
          id?: string
          institution_id: string
          is_current?: boolean
          name: string
          starts_on?: string | null
        }
        Update: {
          created_at?: string
          ends_on?: string | null
          id?: string
          institution_id?: string
          is_current?: boolean
          name?: string
          starts_on?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "academic_sessions_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      audit_logs: {
        Row: {
          action: string
          actor_id: string | null
          created_at: string
          details: NonNullable<Json>
          entity_id: string | null
          entity_type: string
          id: number
          institution_id: string | null
        }
        ComputedFields: never
        Insert: {
          action: string
          actor_id?: string | null
          created_at?: string
          details?: NonNullable<Json>
          entity_id?: string | null
          entity_type: string
          id?: never
          institution_id?: string | null
        }
        Update: {
          action?: string
          actor_id?: string | null
          created_at?: string
          details?: NonNullable<Json>
          entity_id?: string | null
          entity_type?: string
          id?: never
          institution_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "audit_logs_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      classes: {
        Row: {
          academic_level: string | null
          academic_session_id: string | null
          capacity: number | null
          course_id: string
          created_at: string
          created_by: string | null
          department_id: string | null
          id: string
          institution_id: string
          lecturer_name: string | null
          name: string
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          academic_level?: string | null
          academic_session_id?: string | null
          capacity?: number | null
          course_id: string
          created_at?: string
          created_by?: string | null
          department_id?: string | null
          id?: string
          institution_id: string
          lecturer_name?: string | null
          name: string
          status?: string
          updated_at?: string
        }
        Update: {
          academic_level?: string | null
          academic_session_id?: string | null
          capacity?: number | null
          course_id?: string
          created_at?: string
          created_by?: string | null
          department_id?: string | null
          id?: string
          institution_id?: string
          lecturer_name?: string | null
          name?: string
          status?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "classes_academic_session_id_institution_id_fkey"
            columns: ["academic_session_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "academic_sessions"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "classes_course_id_institution_id_fkey"
            columns: ["course_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "courses"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "classes_department_id_institution_id_fkey"
            columns: ["department_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "departments"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "classes_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      course_rep_assignments: {
        Row: {
          assigned_at: string
          assigned_by: string
          class_id: string
          course_rep_user_id: string
          id: string
          institution_id: string
          revoked_at: string | null
          revoked_by: string | null
        }
        Insert: {
          assigned_at?: string
          assigned_by: string
          class_id: string
          course_rep_user_id: string
          id?: string
          institution_id: string
          revoked_at?: string | null
          revoked_by?: string | null
        }
        Update: {
          assigned_at?: string
          assigned_by?: string
          class_id?: string
          course_rep_user_id?: string
          id?: string
          institution_id?: string
          revoked_at?: string | null
        }
        Relationships: []
      }
      courses: {
        Row: {
          code: string
          created_at: string
          credit_units: number | null
          department_id: string | null
          description: string | null
          id: string
          institution_id: string
          status: string
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          code: string
          created_at?: string
          credit_units?: number | null
          department_id?: string | null
          description?: string | null
          id?: string
          institution_id: string
          status?: string
          title: string
          updated_at?: string
        }
        Update: {
          code?: string
          created_at?: string
          credit_units?: number | null
          department_id?: string | null
          description?: string | null
          id?: string
          institution_id?: string
          status?: string
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "courses_department_id_institution_id_fkey"
            columns: ["department_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "departments"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "courses_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      departments: {
        Row: {
          code: string | null
          created_at: string
          id: string
          institution_id: string
          name: string
          status: string
        }
        ComputedFields: never
        Insert: {
          code?: string | null
          created_at?: string
          id?: string
          institution_id: string
          name: string
          status?: string
        }
        Update: {
          code?: string | null
          created_at?: string
          id?: string
          institution_id?: string
          name?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "departments_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      enrollments: {
        Row: {
          class_id: string
          enrolled_at: string
          id: string
          institution_id: string
          status: string
          student_id: string
        }
        ComputedFields: never
        Insert: {
          class_id: string
          enrolled_at?: string
          id?: string
          institution_id: string
          status?: string
          student_id: string
        }
        Update: {
          class_id?: string
          enrolled_at?: string
          id?: string
          institution_id?: string
          status?: string
          student_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "enrollments_class_id_institution_id_fkey"
            columns: ["class_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "classes"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "enrollments_institution_id_student_id_fkey"
            columns: ["institution_id", "student_id"]
            isOneToOne: false
            referencedRelation: "institution_memberships"
            referencedColumns: ["institution_id", "user_id"]
          },
        ]
      }
      institution_memberships: {
        Row: {
          academic_level: string | null
          created_at: string
          department_id: string | null
          id: string
          institution_id: string
          matric_number: string | null
          matric_number_normalized: string | null
          matric_verification_status: string
          matric_verified_at: string | null
          matric_verified_by: string | null
          matric_verification_method: string | null
          role: string
          staff_number: string | null
          status: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          academic_level?: string | null
          created_at?: string
          department_id?: string | null
          id?: string
          institution_id: string
          matric_number?: string | null
          matric_number_normalized?: string | null
          matric_verification_status?: string
          matric_verified_at?: string | null
          matric_verified_by?: string | null
          matric_verification_method?: string | null
          role: string
          staff_number?: string | null
          status?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          academic_level?: string | null
          created_at?: string
          department_id?: string | null
          id?: string
          institution_id?: string
          matric_number?: string | null
          matric_number_normalized?: string | null
          matric_verification_status?: string
          matric_verified_at?: string | null
          matric_verified_by?: string | null
          matric_verification_method?: string | null
          role?: string
          staff_number?: string | null
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "institution_memberships_department_id_institution_id_fkey"
            columns: ["department_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "departments"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "institution_memberships_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      institutions: {
        Row: {
          country_code: string
          created_at: string
          id: string
          name: string
          slug: string
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          country_code?: string
          created_at?: string
          id?: string
          name: string
          slug: string
          status?: string
          updated_at?: string
        }
        Update: {
          country_code?: string
          created_at?: string
          id?: string
          name?: string
          slug?: string
          status?: string
          updated_at?: string
        }
        Relationships: []
      }
      keynotes: {
        Row: {
          attachment_path: string | null
          author_id: string
          class_id: string | null
          content: string
          created_at: string
          id: string
          institution_id: string
          published_at: string | null
          status: string
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          attachment_path?: string | null
          author_id: string
          class_id?: string | null
          content: string
          created_at?: string
          id?: string
          institution_id: string
          published_at?: string | null
          status?: string
          title: string
          updated_at?: string
        }
        Update: {
          attachment_path?: string | null
          author_id?: string
          class_id?: string | null
          content?: string
          created_at?: string
          id?: string
          institution_id?: string
          published_at?: string | null
          status?: string
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "keynotes_class_id_institution_id_fkey"
            columns: ["class_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "classes"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "keynotes_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      notifications: {
        Row: {
          body: string
          category: string
          created_at: string
          data: NonNullable<Json>
          id: string
          read_at: string | null
          reminder_id: string | null
          title: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          body: string
          category?: string
          created_at?: string
          data?: NonNullable<Json>
          id?: string
          read_at?: string | null
          reminder_id?: string | null
          title: string
          user_id: string
        }
        Update: {
          body?: string
          category?: string
          created_at?: string
          data?: NonNullable<Json>
          id?: string
          read_at?: string | null
          reminder_id?: string | null
          title?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notifications_reminder_id_fkey"
            columns: ["reminder_id"]
            isOneToOne: true
            referencedRelation: "reminders"
            referencedColumns: ["id"]
          },
        ]
      }
      platform_roles: {
        Row: {
          granted_at: string
          granted_by: string | null
          revoked_at: string | null
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          granted_at?: string
          granted_by?: string | null
          revoked_at?: string | null
          role: string
          user_id: string
        }
        Update: {
          granted_at?: string
          granted_by?: string | null
          revoked_at?: string | null
          role?: string
          user_id?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          avatar_path: string | null
          created_at: string
          full_name: string
          id: string
          phone: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          avatar_path?: string | null
          created_at?: string
          full_name?: string
          id: string
          phone?: string | null
          updated_at?: string
        }
        Update: {
          avatar_path?: string | null
          created_at?: string
          full_name?: string
          id?: string
          phone?: string | null
          updated_at?: string
        }
        Relationships: []
      }
      reminders: {
        Row: {
          channel: string
          class_id: string | null
          created_at: string
          id: string
          remind_at: string
          status: string
          timetable_entry_id: string | null
          title: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          channel?: string
          class_id?: string | null
          created_at?: string
          id?: string
          remind_at: string
          status?: string
          timetable_entry_id?: string | null
          title: string
          user_id: string
        }
        Update: {
          channel?: string
          class_id?: string | null
          created_at?: string
          id?: string
          remind_at?: string
          status?: string
          timetable_entry_id?: string | null
          title?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "reminders_class_id_fkey"
            columns: ["class_id"]
            isOneToOne: false
            referencedRelation: "classes"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reminders_timetable_entry_id_fkey"
            columns: ["timetable_entry_id"]
            isOneToOne: false
            referencedRelation: "timetable_entries"
            referencedColumns: ["id"]
          },
        ]
      }
      student_roster: {
        Row: {
          auth_login_email: string | null
          auth_user_id: string | null
          created_at: string
          department_id: string
          display_name: string | null
          id: string
          import_batch_id: string | null
          imported_at: string
          imported_by: string
          institution_id: string
          matric_number: string
          matric_number_normalized: string
          password_reset_required: boolean
          status: "pending_claim" | "claimed" | "suspended" | "revoked"
          updated_at: string
        }
        Insert: {
          auth_login_email?: never
          auth_user_id?: never
          created_at?: string
          department_id: string
          display_name?: string | null
          id?: string
          import_batch_id?: string | null
          imported_at?: string
          imported_by: string
          institution_id: string
          matric_number: string
          matric_number_normalized: string
          password_reset_required?: never
          status?: "pending_claim"
          updated_at?: string
        }
        Update: {
          auth_login_email?: never
          auth_user_id?: never
          created_at?: string
          department_id?: never
          display_name?: never
          id?: never
          import_batch_id?: never
          imported_at?: never
          imported_by?: never
          institution_id?: never
          matric_number?: never
          matric_number_normalized?: never
          password_reset_required?: never
          status?: "pending_claim" | "claimed" | "suspended" | "revoked"
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "student_roster_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "student_roster_institution_department_fk"
            columns: ["department_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "departments"
            referencedColumns: ["id", "institution_id"]
          },
        ]
      }
      student_claim_codes: {
        Row: {
          code_hash: string
          consumed_at: string | null
          created_at: string
          expires_at: string
          id: string
          issued_by: string
          reservation_expires_at: string | null
          reservation_id: string | null
          revoked_at: string | null
          roster_id: string
        }
        Insert: {
          code_hash: string
          consumed_at?: string | null
          created_at?: string
          expires_at: string
          id?: string
          issued_by: string
          reservation_expires_at?: string | null
          reservation_id?: string | null
          revoked_at?: string | null
          roster_id: string
        }
        Update: {
          code_hash?: string
          consumed_at?: string | null
          created_at?: string
          expires_at?: string
          id?: string
          issued_by?: string
          reservation_expires_at?: string | null
          reservation_id?: string | null
          revoked_at?: string | null
          roster_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "student_claim_codes_roster_id_fkey"
            columns: ["roster_id"]
            isOneToOne: false
            referencedRelation: "student_roster"
            referencedColumns: ["id"]
          },
        ]
      }
      auth_rate_limits: {
        Row: {
          attempt_count: number
          blocked_until: string | null
          bucket_hash: string
          bucket_type: "ip" | "matric"
          updated_at: string
          window_started_at: string
        }
        Insert: {
          attempt_count?: number
          blocked_until?: string | null
          bucket_hash: string
          bucket_type: "ip" | "matric"
          updated_at?: string
          window_started_at?: string
        }
        Update: {
          attempt_count?: number
          blocked_until?: string | null
          bucket_hash?: string
          bucket_type?: "ip" | "matric"
          updated_at?: string
          window_started_at?: string
        }
        Relationships: []
      }
      student_workspace_data: {
        Row: {
          created_at: string
          updated_at: string
          user_id: string
          workspace_data: Json
        }
        Insert: {
          created_at?: string
          updated_at?: string
          user_id: string
          workspace_data?: Json
        }
        Update: {
          created_at?: string
          updated_at?: string
          user_id?: string
          workspace_data?: Json
        }
        Relationships: []
      }
      system_settings: {
        Row: {
          key: string
          updated_at: string
          updated_by: string | null
          value: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          key: string
          updated_at?: string
          updated_by?: string | null
          value?: NonNullable<Json>
        }
        Update: {
          key?: string
          updated_at?: string
          updated_by?: string | null
          value?: NonNullable<Json>
        }
        Relationships: []
      }
      timetable_entries: {
        Row: {
          class_id: string
          created_at: string
          day_of_week: number
          ends_at: string
          id: string
          institution_id: string
          lecturer_name: string | null
          notes: string | null
          starts_at: string
          timetable_id: string
          venue: string | null
        }
        ComputedFields: never
        Insert: {
          class_id: string
          created_at?: string
          day_of_week: number
          ends_at: string
          id?: string
          institution_id: string
          lecturer_name?: string | null
          notes?: string | null
          starts_at: string
          timetable_id: string
          venue?: string | null
        }
        Update: {
          class_id?: string
          created_at?: string
          day_of_week?: number
          ends_at?: string
          id?: string
          institution_id?: string
          lecturer_name?: string | null
          notes?: string | null
          starts_at?: string
          timetable_id?: string
          venue?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "timetable_entries_class_id_institution_id_fkey"
            columns: ["class_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "classes"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "timetable_entries_timetable_id_institution_id_fkey"
            columns: ["timetable_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "timetables"
            referencedColumns: ["id", "institution_id"]
          },
        ]
      }
      timetables: {
        Row: {
          academic_session_id: string | null
          created_at: string
          conflict_reviewed_at: string | null
          conflict_reviewed_by: string | null
          conflict_review_note: string | null
          department_id: string | null
          id: string
          institution_id: string
          published_at: string | null
          published_by: string | null
          source_file_path: string | null
          status: string
          title: string
          updated_at: string
          uploaded_by: string | null
        }
        ComputedFields: never
        Insert: {
          academic_session_id?: string | null
          created_at?: string
          conflict_reviewed_at?: string | null
          conflict_reviewed_by?: string | null
          conflict_review_note?: string | null
          department_id?: string | null
          id?: string
          institution_id: string
          published_at?: string | null
          published_by?: string | null
          source_file_path?: string | null
          status?: string
          title: string
          updated_at?: string
          uploaded_by?: string | null
        }
        Update: {
          academic_session_id?: string | null
          created_at?: string
          conflict_reviewed_at?: string | null
          conflict_reviewed_by?: string | null
          conflict_review_note?: string | null
          department_id?: string | null
          id?: string
          institution_id?: string
          published_at?: string | null
          published_by?: string | null
          source_file_path?: string | null
          status?: string
          title?: string
          updated_at?: string
          uploaded_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "timetables_academic_session_id_institution_id_fkey"
            columns: ["academic_session_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "academic_sessions"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "timetables_department_id_institution_id_fkey"
            columns: ["department_id", "institution_id"]
            isOneToOne: false
            referencedRelation: "departments"
            referencedColumns: ["id", "institution_id"]
          },
          {
            foreignKeyName: "timetables_institution_id_fkey"
            columns: ["institution_id"]
            isOneToOne: false
            referencedRelation: "institutions"
            referencedColumns: ["id"]
          },
        ]
      }
      user_push_subscriptions: {
        Row: {
          auth_secret: string
          created_at: string
          endpoint: string
          id: string
          p256dh: string
          updated_at: string
          user_agent: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          auth_secret: string
          created_at?: string
          endpoint: string
          id?: string
          p256dh: string
          updated_at?: string
          user_agent?: string | null
          user_id: string
        }
        Update: {
          auth_secret?: string
          created_at?: string
          endpoint?: string
          id?: string
          p256dh?: string
          updated_at?: string
          user_agent?: string | null
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      register_student_membership: {
        Args: { p_institution_id: string; p_matric_number?: string | null }
        Returns: string
      }
      verify_student_matric_number: {
        Args: { p_membership_id: string; p_verified: boolean; p_method: string; p_evidence_reference: string }
        Returns: boolean
      }
      admin_create_timetable_draft: {
        Args: { p_institution_id: string; p_department_id: string; p_academic_session_id: string; p_title: string; p_entries: Json }
        Returns: string
      }
      admin_publish_timetable: {
        Args: { p_timetable_id: string }
        Returns: undefined
      }
      student_select_department: {
        Args: { p_department_id: string }
        Returns: undefined
      }
      admin_verify_student_and_assign_cohort: {
        Args: {
          p_membership_id: string
          p_verified: boolean
          p_method: string
          p_evidence_reference: string
          p_department_id: string | null
          p_academic_level: string | null
        }
        Returns: boolean
      }
    }
        Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
