
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "public": {
          Tables: {
            "calendar_entries": {
                  Row: {
                    "buffer_minutes_snapshot": number | null,"created_at": string,"customer_id": string | null,"duration_minutes_snapshot": number | null,"ends_at": string,"establishment_id": string,"id": string,"idempotency_key": string | null,"kind": string,"price_cents_snapshot": number | null,"professional_id": string,"service_id": string | null,"service_name_snapshot": string | null,"starts_at": string,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "buffer_minutes_snapshot"?: number | null,"created_at"?: string,"customer_id"?: string | null,"duration_minutes_snapshot"?: number | null,"ends_at": string,"establishment_id": string,"id"?: string,"idempotency_key"?: string | null,"kind": string,"price_cents_snapshot"?: number | null,"professional_id": string,"service_id"?: string | null,"service_name_snapshot"?: string | null,"starts_at": string,"status"?: string
                  }
                  Update: {
                    "buffer_minutes_snapshot"?: number | null,"created_at"?: string,"customer_id"?: string | null,"duration_minutes_snapshot"?: number | null,"ends_at"?: string,"establishment_id"?: string,"id"?: string,"idempotency_key"?: string | null,"kind"?: string,"price_cents_snapshot"?: number | null,"professional_id"?: string,"service_id"?: string | null,"service_name_snapshot"?: string | null,"starts_at"?: string,"status"?: string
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
                    "category_id": string,"city": string,"created_at": string,"description": string,"id": string,"image_path": string,"is_demo": boolean,"name": string,"neighborhood": string,"published": boolean,"slug": string,"state_code": string,"timezone": string
                  }
                  ComputedFields: never
                  Insert: {
                    "category_id": string,"city": string,"created_at"?: string,"description"?: string,"id"?: string,"image_path"?: string,"is_demo"?: boolean,"name": string,"neighborhood": string,"published"?: boolean,"slug": string,"state_code"?: string,"timezone"?: string
                  }
                  Update: {
                    "category_id"?: string,"city"?: string,"created_at"?: string,"description"?: string,"id"?: string,"image_path"?: string,"is_demo"?: boolean,"name"?: string,"neighborhood"?: string,"published"?: boolean,"slug"?: string,"state_code"?: string,"timezone"?: string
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
                    "active": boolean,"bio": string,"display_name": string,"establishment_id": string,"id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"bio"?: string,"display_name": string,"establishment_id": string,"id"?: string
                  }
                  Update: {
                    "active"?: boolean,"bio"?: string,"display_name"?: string,"establishment_id"?: string,"id"?: string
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
                    "created_at": string,"display_name": string,"id": string,"phone": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"display_name": string,"id": string,"phone"?: string | null
                  }
                  Update: {
                    "created_at"?: string,"display_name"?: string,"id"?: string,"phone"?: string | null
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
            "search_catalog":
{ Args: { "p_category"?: string,"p_city": string,"p_limit"?: number,"p_offset"?: number,"p_query"?: string,"p_sort"?: string }; Returns: {
              "category_id": string,"city": string,"description": string,"id": string,"image_path": string,"is_demo": boolean,"name": string,"neighborhood": string,"price_cents": number,"slug": string,"total_count": number
            }[]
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
