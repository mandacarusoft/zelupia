
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "public": {
          Tables: {
            "calendar_entries": {
                  Row: {
                    "buffer_minutes_snapshot": number | null,"cancellation_reason": string | null,"created_at": string,"customer_id": string | null,"duration_minutes_snapshot": number | null,"ends_at": string,"establishment_id": string,"id": string,"idempotency_key": string | null,"kind": string,"payment_claimed_at": string | null,"payment_confirmed_at": string | null,"payment_due_cents": number | null,"payment_method": string | null,"payment_status": string | null,"price_cents_snapshot": number | null,"professional_id": string,"service_id": string | null,"service_name_snapshot": string | null,"starts_at": string,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "buffer_minutes_snapshot"?: number | null,"cancellation_reason"?: string | null,"created_at"?: string,"customer_id"?: string | null,"duration_minutes_snapshot"?: number | null,"ends_at": string,"establishment_id": string,"id"?: string,"idempotency_key"?: string | null,"kind": string,"payment_claimed_at"?: string | null,"payment_confirmed_at"?: string | null,"payment_due_cents"?: number | null,"payment_method"?: string | null,"payment_status"?: string | null,"price_cents_snapshot"?: number | null,"professional_id": string,"service_id"?: string | null,"service_name_snapshot"?: string | null,"starts_at": string,"status"?: string
                  }
                  Update: {
                    "buffer_minutes_snapshot"?: number | null,"cancellation_reason"?: string | null,"created_at"?: string,"customer_id"?: string | null,"duration_minutes_snapshot"?: number | null,"ends_at"?: string,"establishment_id"?: string,"id"?: string,"idempotency_key"?: string | null,"kind"?: string,"payment_claimed_at"?: string | null,"payment_confirmed_at"?: string | null,"payment_due_cents"?: number | null,"payment_method"?: string | null,"payment_status"?: string | null,"price_cents_snapshot"?: number | null,"professional_id"?: string,"service_id"?: string | null,"service_name_snapshot"?: string | null,"starts_at"?: string,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "calendar_entries_professional_id_establishment_id_fkey"
      columns: ["professional_id","establishment_id"]
isOneToOne: false
      referencedRelation: "professionals"
      referencedColumns: ["id","establishment_id"]
    },{
      foreignKeyName: "calendar_entries_professional_id_service_id_establishment__fkey"
      columns: ["professional_id","service_id","establishment_id"]
isOneToOne: false
      referencedRelation: "professional_services"
      referencedColumns: ["professional_id","service_id","establishment_id"]
    },{
      foreignKeyName: "calendar_entries_service_id_establishment_id_fkey"
      columns: ["service_id","establishment_id"]
isOneToOne: false
      referencedRelation: "services"
      referencedColumns: ["id","establishment_id"]
    }
                  ]
                },"categories": {
                  Row: {
                    "active": boolean,"description": string,"display_order": number,"id": string,"name": string
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"description"?: string,"display_order"?: number,"id": string,"name": string
                  }
                  Update: {
                    "active"?: boolean,"description"?: string,"display_order"?: number,"id"?: string,"name"?: string
                  }
                  Relationships: [
                    
                  ]
                },"establishment_members": {
                  Row: {
                    "created_at": string,"establishment_id": string,"permission": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"establishment_id": string,"permission": string,"user_id": string
                  }
                  Update: {
                    "created_at"?: string,"establishment_id"?: string,"permission"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "establishment_members_establishment_id_fkey"
      columns: ["establishment_id"]
isOneToOne: false
      referencedRelation: "establishments"
      referencedColumns: ["id"]
    }
                  ]
                },"establishments": {
                  Row: {
                    "cancellation_notice_minutes": number,"category_id": string,"city": string,"cover_path": string | null,"created_at": string,"description": string,"ibge_code": string | null,"id": string,"image_path": string,"is_demo": boolean,"logo_path": string | null,"name": string,"neighborhood": string,"payment_methods": (string)[],"postal_code": string | null,"published": boolean,"review_status": string,"slug": string,"state_code": string,"street": string | null,"street_number": string | null,"timezone": string
                  }
                  ComputedFields: never
                  Insert: {
                    "cancellation_notice_minutes"?: number,"category_id": string,"city": string,"cover_path"?: string | null,"created_at"?: string,"description"?: string,"ibge_code"?: string | null,"id"?: string,"image_path"?: string,"is_demo"?: boolean,"logo_path"?: string | null,"name": string,"neighborhood": string,"payment_methods"?: (string)[],"postal_code"?: string | null,"published"?: boolean,"review_status"?: string,"slug": string,"state_code"?: string,"street"?: string | null,"street_number"?: string | null,"timezone"?: string
                  }
                  Update: {
                    "cancellation_notice_minutes"?: number,"category_id"?: string,"city"?: string,"cover_path"?: string | null,"created_at"?: string,"description"?: string,"ibge_code"?: string | null,"id"?: string,"image_path"?: string,"is_demo"?: boolean,"logo_path"?: string | null,"name"?: string,"neighborhood"?: string,"payment_methods"?: (string)[],"postal_code"?: string | null,"published"?: boolean,"review_status"?: string,"slug"?: string,"state_code"?: string,"street"?: string | null,"street_number"?: string | null,"timezone"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "establishments_category_id_fkey"
      columns: ["category_id"]
isOneToOne: false
      referencedRelation: "categories"
      referencedColumns: ["id"]
    }
                  ]
                },"professional_services": {
                  Row: {
                    "establishment_id": string,"professional_id": string,"service_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "establishment_id": string,"professional_id": string,"service_id": string
                  }
                  Update: {
                    "establishment_id"?: string,"professional_id"?: string,"service_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "professional_services_professional_id_establishment_id_fkey"
      columns: ["professional_id","establishment_id"]
isOneToOne: false
      referencedRelation: "professionals"
      referencedColumns: ["id","establishment_id"]
    },{
      foreignKeyName: "professional_services_service_id_establishment_id_fkey"
      columns: ["service_id","establishment_id"]
isOneToOne: false
      referencedRelation: "services"
      referencedColumns: ["id","establishment_id"]
    }
                  ]
                },"professionals": {
                  Row: {
                    "active": boolean,"bio": string,"display_name": string,"establishment_id": string,"id": string,"photo_path": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"bio"?: string,"display_name": string,"establishment_id": string,"id"?: string,"photo_path"?: string | null
                  }
                  Update: {
                    "active"?: boolean,"bio"?: string,"display_name"?: string,"establishment_id"?: string,"id"?: string,"photo_path"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "professionals_establishment_id_fkey"
      columns: ["establishment_id"]
isOneToOne: false
      referencedRelation: "establishments"
      referencedColumns: ["id"]
    }
                  ]
                },"profiles": {
                  Row: {
                    "avatar_path": string | null,"created_at": string,"display_name": string,"id": string,"phone": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "avatar_path"?: string | null,"created_at"?: string,"display_name": string,"id": string,"phone"?: string | null
                  }
                  Update: {
                    "avatar_path"?: string | null,"created_at"?: string,"display_name"?: string,"id"?: string,"phone"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"services": {
                  Row: {
                    "active": boolean,"buffer_minutes": number,"category_id": string,"description": string,"duration_minutes": number,"establishment_id": string,"id": string,"name": string,"price_cents": number
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"buffer_minutes"?: number,"category_id": string,"description"?: string,"duration_minutes": number,"establishment_id": string,"id"?: string,"name": string,"price_cents": number
                  }
                  Update: {
                    "active"?: boolean,"buffer_minutes"?: number,"category_id"?: string,"description"?: string,"duration_minutes"?: number,"establishment_id"?: string,"id"?: string,"name"?: string,"price_cents"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "services_category_id_fkey"
      columns: ["category_id"]
isOneToOne: false
      referencedRelation: "categories"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "services_establishment_id_fkey"
      columns: ["establishment_id"]
isOneToOne: false
      referencedRelation: "establishments"
      referencedColumns: ["id"]
    }
                  ]
                },"weekly_availability": {
                  Row: {
                    "end_minute": number,"establishment_id": string,"id": string,"professional_id": string,"start_minute": number,"weekday": number
                  }
                  ComputedFields: never
                  Insert: {
                    "end_minute": number,"establishment_id": string,"id"?: string,"professional_id": string,"start_minute": number,"weekday": number
                  }
                  Update: {
                    "end_minute"?: number,"establishment_id"?: string,"id"?: string,"professional_id"?: string,"start_minute"?: number,"weekday"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "weekly_availability_professional_id_establishment_id_fkey"
      columns: ["professional_id","establishment_id"]
isOneToOne: false
      referencedRelation: "professionals"
      referencedColumns: ["id","establishment_id"]
    }
                  ]
                }
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "accept_legal_terms":
{ Args: { "p_version": string }; Returns: undefined
                           },
"admin_billing_list":
{ Args: { "p_limit"?: number,"p_offset"?: number,"p_query"?: string,"p_status"?: string }; Returns: {
              "admin_note": string,"blocked": boolean,"city": string,"created_at": string,"days_left": number,"ends_at": string,"id": string,"last_payment_at": string,"name": string,"owner_email": string,"owner_name": string,"paid_until": string,"plan_status": string,"review_status": string,"status": string,"total_count": number,"trial_ends_at": string
            }[]
                           },
"admin_customers":
{ Args: { "p_limit"?: number,"p_offset"?: number,"p_query"?: string }; Returns: {
              "appointments": number,"created_at": string,"display_name": string,"email": string,"id": string,"phone": string,"total_count": number
            }[]
                           },
"claim_session":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"dismiss_login_alert":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"end_all_sessions":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"admin_payment_spaces":
{ Args: { "p_allowed"?: string,"p_limit"?: number,"p_offset"?: number,"p_query"?: string }; Returns: {
              "allowed": boolean,"allowed_at": string,"city": string,"configured": boolean,"enabled": boolean,"id": string,"name": string,"owner_email": string,"owner_name": string,"total_count": number
            }[]
                           },
"admin_platform_settings":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"admin_save_platform_settings":
{ Args: { "p_grace_days": number,"p_instructions": string,"p_period_days": number,"p_pix_city": string,"p_pix_holder": string,"p_pix_key": string,"p_pix_key_type": string,"p_plan_name": string,"p_price_cents": number,"p_support": string,"p_trial_days": number }; Returns: undefined
                           },
"admin_set_billing":
{ Args: { "p_action": string,"p_days"?: number,"p_note"?: string,"p_space": string,"p_until"?: string }; Returns: undefined
                           },
"admin_set_payments_allowed":
{ Args: { "p_allowed": boolean,"p_space": string }; Returns: undefined
                           },
"audit_events":
{ Args: { "p_limit"?: number,"p_offset"?: number }; Returns: {
              "action": string,"actor_name": string,"created_at": string,"id": number,"space_name": string,"total_count": number
            }[]
                           },
"available_slots":
{ Args: { "p_day": string,"p_professional": string,"p_service": string }; Returns: {
              "ends_at": string,"starts_at": string
            }[]
                           },
"block_local":
{ Args: { "p_end": string,"p_professional": string,"p_start": string }; Returns: string
                           },
"book_appointment":
{ Args: { "p_expected_duration": number,"p_expected_price": number,"p_key": string,"p_payment_method"?: string,"p_professional": string,"p_service": string,"p_starts_at": string }; Returns: string
                           },
"booking_payment_info":
{ Args: { "p_space": string }; Returns: Json
                           },
"catalog_cities":
{ Args: Record<PropertyKey, never>; Returns: {
              "city": string,"state_code": string
            }[]
                           },
"change_appointment":
{ Args: { "p_id": string,"p_reason"?: string,"p_status": string }; Returns: undefined
                           },
"claim_payment":
{ Args: { "p_id": string }; Returns: undefined
                           },
"create_block":
{ Args: { "p_ends_at": string,"p_professional": string,"p_starts_at": string }; Returns: string
                           },
"create_space":
{ Args: { "p_category": string,"p_city": string,"p_marketing"?: boolean,"p_name": string,"p_neighborhood": string,"p_terms_version": string }; Returns: string
                           },
"dashboard_metrics":
{ Args: { "p_from": string,"p_space": string,"p_to": string }; Returns: Json
                           },
"give_professional_access":
{ Args: { "p_email": string,"p_password"?: string,"p_professional": string }; Returns: string
                           },
"list_appointments":
{ Args: { "p_from": string,"p_limit"?: number,"p_offset"?: number,"p_professional"?: string,"p_scope": string,"p_space": string,"p_status"?: string,"p_to": string }; Returns: {
              "customer_name": string,"customer_phone": string,"ends_at": string,"establishment_id": string,"id": string,"kind": string,"payment_claimed_at": string,"payment_due_cents": number,"payment_method": string,"payment_status": string,"price_cents": number,"professional_id": string,"professional_name": string,"service_id": string,"service_name": string,"space_name": string,"space_payment_methods": (string)[],"starts_at": string,"status": string,"timezone": string,"original_starts_at": string | null,"rescheduled_at": string | null,"rescheduled_by": string | null,"total_count": number
            }[]
                           },
"mark_payment":
{ Args: { "p_id": string,"p_paid": boolean }; Returns: undefined
                           },
"mark_notifications_read":
{ Args: { "p_audience"?: string,"p_ids"?: string[] | null }; Returns: undefined
                           },
"my_access":
{ Args: Record<PropertyKey, never>; Returns: {
              "establishment_id": string,"is_admin": boolean,"permission": string
            }[]
                           },
"my_legal_status":
{ Args: Record<PropertyKey, never>; Returns: {
              "accepted": boolean,"current_version": string
            }[]
                           },
"my_notifications":
{ Args: { "p_audience"?: string,"p_limit"?: number }; Returns: {
              "appointment_id": string | null,"audience": string,"created_at": string,"data": Json,"establishment_id": string | null,"id": string,"kind": string,"read_at": string | null
            }[]
                           },
"my_work":
{ Args: Record<PropertyKey, never>; Returns: {
              "establishment_id": string,"establishment_name": string,"permission": string,"professional_id": string,"professional_name": string,"professional_photo": string
            }[]
                           },
"remove_professional_access":
{ Args: { "p_professional": string }; Returns: undefined
                           },
"reschedule_appointment":
{ Args: { "p_expected_duration": number,"p_expected_price": number,"p_id": string,"p_key": string,"p_starts_at": string }; Returns: string
                           },
"review_space":
{ Args: { "p_id": string,"p_status": string }; Returns: undefined
                           },
"save_category":
{ Args: { "p_active": boolean,"p_description": string,"p_id": string,"p_name": string,"p_order": number }; Returns: undefined
                           },
"save_day_hours":
{ Args: { "p_break_end": number,"p_break_start": number,"p_end": number,"p_professional": string,"p_start": number,"p_weekday": number }; Returns: undefined
                           },
"save_hours":
{ Args: { "p_end": number,"p_id": string,"p_professional": string,"p_remove"?: boolean,"p_start": number,"p_weekday": number }; Returns: string
                           },
"unread_notifications":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"save_payment_methods":
{ Args: { "p_methods": (string)[],"p_space": string }; Returns: undefined
                           },
"save_professional":
{ Args: { "p_active": boolean,"p_bio": string,"p_id": string,"p_name": string,"p_services": (string)[],"p_space": string }; Returns: string
                           },
"save_service":
{ Args: { "p_active": boolean,"p_buffer": number,"p_category": string,"p_duration": number,"p_id": string,"p_name": string,"p_price": number,"p_space": string }; Returns: string
                           },
"save_space":
{ Args: { "p_category": string,"p_city": string,"p_description": string,"p_id": string,"p_name": string,"p_neighborhood": string,"p_notice": number,"p_timezone": string }; Returns: undefined
                           },
"save_space_address":
{ Args: { "p_city": string,"p_ibge": string,"p_neighborhood": string,"p_number": string,"p_postal_code": string,"p_space": string,"p_state": string,"p_street": string }; Returns: undefined
                           },
"save_space_payment_settings":
{ Args: { "p_deposit_percent": number,"p_enabled": boolean,"p_instructions": string,"p_pix_city": string,"p_pix_holder": string,"p_pix_key": string,"p_pix_key_type": string,"p_space": string,"p_whatsapp": string }; Returns: undefined
                           },
"search_catalog":
{ Args: { "p_category"?: string,"p_city": string,"p_limit"?: number,"p_offset"?: number,"p_query"?: string,"p_sort"?: string }; Returns: {
              "category_id": string,"city": string,"cover_path": string,"description": string,"id": string,"image_path": string,"is_demo": boolean,"logo_path": string,"name": string,"neighborhood": string,"price_cents": number,"slug": string,"total_count": number
            }[]
                           },
"session_active":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"session_status":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"set_my_avatar":
{ Args: { "p_path": string }; Returns: string
                           },
"set_payment_method":
{ Args: { "p_id": string,"p_method": string }; Returns: undefined
                           },
"set_professional_photo":
{ Args: { "p_path": string,"p_professional": string }; Returns: string
                           },
"set_space_image":
{ Args: { "p_kind": string,"p_path": string,"p_space": string }; Returns: string
                           },
"set_space_marketing_consent":
{ Args: { "p_granted": boolean,"p_space": string }; Returns: undefined
                           },
"space_billing":
{ Args: { "p_space": string }; Returns: Json
                           },
"space_marketing_consent":
{ Args: { "p_space": string }; Returns: boolean
                           },
"space_members":
{ Args: { "p_space": string }; Returns: {
              "display_name": string,"email": string,"permission": string,"user_id": string
            }[]
                           },
"space_payment_settings":
{ Args: { "p_space": string }; Returns: Json
                           },
"space_payments_allowed":
{ Args: { "p_space": string }; Returns: boolean
                           },
"team_members":
{ Args: { "p_space": string }; Returns: {
              "display_name": string,"email": string,"pending_password": boolean,"permission": string,"professional_id": string,"professional_name": string,"user_id": string
            }[]
                           },
"trial_offer":
{ Args: Record<PropertyKey, never>; Returns: Json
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

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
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
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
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
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "public": {
          Enums: {
            
          }
        }
} as const
