export type BackofficeRole = "admin" | "support";

export interface Profile {
  id: string;
  full_name: string | null;
  role: string | null;
  status: string | null;
}

export interface DashboardStats {
  users?: {
    total?: number;
    active?: number;
    frozen_wallets?: number;
    new_today?: number;
  };
  agents?: {
    total?: number;
    active?: number;
    pending?: number;
  };
  merchants?: {
    total?: number;
    active?: number;
    pending?: number;
  };
  transactions?: {
    today_count?: number;
    today_volume?: number;
    today_fees?: number;
    today_failed?: number;
    today_transfer?: number;
    today_deposit?: number;
    today_cashout?: number;
    today_payment?: number;
    total_volume?: number;
    total_fees?: number;
  };
}

export interface PagedResponse<T> {
  data: T[];
  total: number;
  page: number;
  limit: number;
}

export interface UserEntry {
  id: string;
  full_name: string;
  phone: string;
  role: string;
  kyc_tier: string;
  status: string;
  created_at: string;
  balance: number;
  is_frozen: boolean;
  currency: string;
}

export interface UserDetailProfile {
  id: string;
  full_name: string | null;
  phone: string | null;
  email?: string | null;
  role: string | null;
  kyc_tier: string | null;
  status: string | null;
  created_at: string;
}

export interface UserDetailWallet {
  id: string;
  user_id: string;
  balance: number;
  locked_balance?: number | null;
  currency: string;
  is_frozen: boolean;
  created_at?: string | null;
  updated_at?: string | null;
}

export interface UserDetailAgent {
  id: string;
  user_id: string;
  shop_name: string | null;
  district?: string | null;
  address?: string | null;
  commission_balance?: number | null;
  commission_rate?: number | null;
  status?: string | null;
  is_active?: boolean | null;
  created_at?: string | null;
}

export interface UserDetailMerchant {
  id: string;
  user_id: string;
  business_name: string | null;
  category?: string | null;
  public_code?: string | null;
  qr_code?: string | null;
  commission_rate?: number | null;
  status?: string | null;
  is_active?: boolean | null;
  created_at?: string | null;
}

export interface UserDetailResponse {
  profile: UserDetailProfile;
  wallet?: UserDetailWallet | null;
  transactions: TransactionEntry[];
  agent?: UserDetailAgent | null;
  merchant?: UserDetailMerchant | null;
}

export interface TransactionEntry {
  id: string;
  reference: string;
  type: string;
  status: string;
  amount: number;
  fees: number;
  currency: string;
  description?: string | null;
  created_at: string;
  sender_name?: string | null;
  sender_phone?: string | null;
  receiver_name?: string | null;
  receiver_phone?: string | null;
}

export interface AgentEntry {
  id: string;
  user_id: string;
  full_name: string;
  phone: string;
  shop_name: string;
  district?: string | null;
  address?: string | null;
  status: string;
  is_active: boolean;
  kyc_status?: string | null;
  commission_balance: number;
  commission_rate: number;
  balance: number;
  created_at: string;
}

export interface MerchantEntry {
  id: string;
  user_id: string;
  full_name: string;
  phone: string;
  business_name: string;
  category?: string | null;
  public_code?: string | null;
  qr_code?: string | null;
  status: string;
  commission_rate: number;
  is_active: boolean;
  kyc_status?: string | null;
  balance: number;
  created_at: string;
}

export interface KycEntry {
  id: string;
  user_id: string;
  user_full_name: string;
  user_phone: string;
  current_kyc_tier: string;
  document_type: string;
  document_number?: string | null;
  file_path: string;
  status: string;
  reviewed_by_name?: string | null;
  reviewed_at?: string | null;
  metadata: Record<string, unknown>;
  created_at: string;
}

export interface AuditEntry {
  id: number;
  action: string;
  entity_type: string;
  entity_id?: string | null;
  metadata: Record<string, unknown>;
  created_at: string;
  actor_name?: string | null;
  actor_role?: string | null;
  target_name?: string | null;
}

export interface DisputeEntry {
  id: string;
  transaction_id: string;
  type: string;
  status: string;
  description: string;
  reporter_name?: string | null;
  reporter_phone?: string | null;
  tx_reference?: string | null;
  tx_amount: number;
  tx_fees: number;
  tx_type: string;
  tx_date: string;
  created_at: string;
  updated_at: string;
}

export interface DisputeListResponse {
  items: DisputeEntry[];
  total: number;
}

export interface DisputeNote {
  id: string;
  content: string;
  is_internal: boolean;
  author_name: string;
  created_at: string;
}

export interface DisputeDetailEntry extends DisputeEntry {
  resolution_note?: string | null;
  reporter_id?: string | null;
  assigned_to?: string | null;
  assigned_name?: string | null;
  tx_status?: string | null;
  tx_receiver_name?: string | null;
  reversal_id?: string | null;
  reversal_date?: string | null;
  reversal_reason?: string | null;
  reversal_executed_by?: string | null;
}

export interface DisputeDetailResponse {
  dispute: DisputeDetailEntry;
  notes: DisputeNote[];
}
