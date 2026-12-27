// API Client for zzBuddy Server

export const API_BASE = (process.env.NEXT_PUBLIC_API_URL || 'http://localhost:3001/api').replace(/\/+$/, '');

// Resolve a server-relative asset path (e.g. /uploads/pets/x.png) to a full URL.
export function resolveAssetUrl(path: string): string {
  if (!path) return '';
  if (/^https?:\/\//i.test(path)) return path;
  try {
    return new URL(path, API_BASE).toString();
  } catch {
    return path;
  }
}

// Derive a default WebSocket URL from the API base URL.
export function getDefaultWsUrl(): string {
  if (process.env.NEXT_PUBLIC_WS_URL) return process.env.NEXT_PUBLIC_WS_URL;
  try {
    const u = new URL(API_BASE, typeof window === 'undefined' ? undefined : window.location.origin);
    u.protocol = u.protocol === 'https:' ? 'wss:' : 'ws:';
    u.pathname = '/ws';
    u.search = '';
    return u.toString();
  } catch {
    return 'ws://localhost:3001/ws';
  }
}

const TOKEN_KEY = 'auth_token';
let cachedToken: string | null | undefined = undefined;
const tokenListeners = new Set<() => void>();

interface ApiResponse<T = unknown> {
  success: boolean;
  status?: number;
  data?: T;
  error?: string;
}

class ApiClient {
  setToken(token: string | null) {
    if (typeof window === 'undefined') return;
    cachedToken = token;
    try {
      if (token) window.localStorage.setItem(TOKEN_KEY, token);
      else window.localStorage.removeItem(TOKEN_KEY);
    } catch {
      // Keep the current tab usable when browser storage is disabled.
    }
    tokenListeners.forEach(listener => listener());
  }

  getToken(): string | null {
    if (typeof window === 'undefined') return null;
    if (cachedToken !== undefined) return cachedToken;
    try {
      cachedToken = window.localStorage.getItem(TOKEN_KEY) || null;
    } catch {
      cachedToken = null;
    }
    return cachedToken;
  }

  subscribeToken(listener: () => void) {
    const onStorage = (event: StorageEvent) => {
      if (event.key !== TOKEN_KEY && event.key !== null) return;
      cachedToken = undefined;
      listener();
    };
    tokenListeners.add(listener);
    window.addEventListener('storage', onStorage);
    return () => {
      tokenListeners.delete(listener);
      window.removeEventListener('storage', onStorage);
    };
  }

  private async request<T>(
    endpoint: string,
    options: RequestInit = {}
  ): Promise<ApiResponse<T>> {
    const headers = new Headers(options.headers);
    if (typeof options.body === 'string') headers.set('Content-Type', 'application/json');
    const token = endpoint === '/auth/login' || endpoint === '/auth/register' ? null : this.getToken();
    if (token) headers.set('Authorization', `Bearer ${token}`);

    try {
      const response = await fetch(`${API_BASE}${endpoint}`, {
        ...options,
        headers,
      });

      const status = response.status;
      // A late response from the previous session must not log out the new user.
      if (status === 401 && !options.signal?.aborted && token && this.getToken() === token) {
        this.setToken(null);
      }
      if (status === 204) return { success: true, status };
      const result = await response.json().catch(() => null);
      if (!response.ok || result?.success !== true) {
        const fallback = response.ok ? 'Invalid server response' : `HTTP ${status}`;
        return { success: false, status, error: typeof result?.error === 'string' ? result.error : fallback };
      }
      return { success: true, status, data: result.data };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Network error',
      };
    }
  }

  // Auth
  async register(username: string, email: string, password: string) {
    return this.request<{ id: string; username: string; email: string }>('/auth/register', {
      method: 'POST',
      body: JSON.stringify({ username, email, password }),
    });
  }

  async login(email: string, password: string) {
    return this.request<{ token: string; expires_at: number; user: User }>('/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email, password }),
    });
  }

  async logout() {
    const result = this.request('/auth/logout', { method: 'POST' });
    this.setToken(null);
    return result;
  }

  async getMe(signal?: AbortSignal) {
    return this.request<User>('/auth/me', { signal });
  }

  // Pet
  async getPet(signal?: AbortSignal) {
    return this.request<Pet>('/pet', { signal });
  }

  async createPet(name: string, species: string) {
    return this.request<Pet>('/pet', {
      method: 'POST',
      body: JSON.stringify({ name, species }),
    });
  }

  async updatePet(pet: Partial<Pet>) {
    return this.request<Pet>('/pet', {
      method: 'PUT',
      body: JSON.stringify(pet),
    });
  }

  async syncPet(pet: Pet) {
    return this.request<{ message: string; pet: Pet }>('/pet/sync', {
      method: 'POST',
      body: JSON.stringify({ pet }),
    });
  }

  async uploadPetImage(file: File) {
    const formData = new FormData();
    formData.append('image', file);

    return this.request<{ message: string; image_url: string; pet: Pet }>('/pet/image', {
      method: 'POST',
      body: formData,
    });
  }

  // Plaza
  async getPlazaPets(signal?: AbortSignal) {
    return this.request<PetPublic[]>('/plaza/pets', { signal });
  }

  async getPlazaMessages() {
    return this.request<Message[]>('/plaza/messages');
  }

  // Rooms
  async getRooms() {
    return this.request<Room[]>('/rooms');
  }

  async createRoom(data: { name: string; description?: string; password?: string; max_members?: number; is_public?: boolean }) {
    return this.request<Room>('/rooms', {
      method: 'POST',
      body: JSON.stringify(data),
    });
  }

  async getRoom(id: string) {
    return this.request<Room>(`/rooms/${id}`);
  }

  async joinRoom(id: string, password?: string) {
    return this.request<{ message: string }>(`/rooms/${id}/join`, {
      method: 'POST',
      body: JSON.stringify({ password }),
    });
  }

  async leaveRoom(id: string) {
    return this.request<{ message: string }>(`/rooms/${id}/leave`, {
      method: 'POST',
    });
  }

  async deleteRoom(id: string) {
    return this.request<{ message: string }>(`/rooms/${id}`, {
      method: 'DELETE',
    });
  }

  // Friends
  async getFriends() {
    return this.request<Friendship[]>('/friends');
  }

  async sendFriendRequest(targetUsername: string) {
    return this.request<{ message: string }>('/friends/request', {
      method: 'POST',
      body: JSON.stringify({ target_username: targetUsername }),
    });
  }

  async acceptFriendRequest(id: string) {
    return this.request<{ message: string }>(`/friends/accept/${id}`, {
      method: 'POST',
    });
  }

  async deleteFriend(id: string) {
    return this.request<{ message: string }>(`/friends/${id}`, {
      method: 'DELETE',
    });
  }

  async getFriendRequests() {
    return this.request<Friendship[]>('/friends/requests');
  }

  // LLM
  async llmChat(messages: { role: string; content: string }[], provider?: string, model?: string, signal?: AbortSignal) {
    return this.request<{ id: string; model: string; content: string }>('/llm/chat', {
      method: 'POST',
      body: JSON.stringify({ messages, provider, model }),
      signal,
    });
  }

  async getLlmProviders(signal?: AbortSignal) {
    return this.request<{ providers: string[] }>('/llm/providers', { signal });
  }

  // Admin
  async adminGetUsers(page = 1, limit = 20, search = '') {
    return this.request<{ users: AdminUser[]; total: number; page: number; total_pages: number }>(`/admin/users?page=${page}&limit=${limit}&search=${encodeURIComponent(search)}`);
  }

  async adminGetUser(id: string) {
    return this.request<AdminUser>(`/admin/users/${id}`);
  }

  async adminUpdateUser(id: string, data: { username?: string; email?: string; role?: 'user' | 'admin' }) {
    return this.request<AdminUser>(`/admin/users/${id}`, {
      method: 'PUT',
      body: JSON.stringify(data),
    });
  }

  async adminDeleteUser(id: string) {
    return this.request<{ message: string }>(`/admin/users/${id}`, {
      method: 'DELETE',
    });
  }

  async adminBanUser(id: string, reason: string) {
    return this.request<{ message: string }>(`/admin/users/${id}/ban`, {
      method: 'POST',
      body: JSON.stringify({ reason }),
    });
  }

  async adminUnbanUser(id: string) {
    return this.request<{ message: string }>(`/admin/users/${id}/unban`, {
      method: 'POST',
    });
  }

  async adminGetRooms(page = 1, limit = 20) {
    return this.request<{ rooms: AdminRoom[]; total: number; page: number; total_pages: number }>(`/admin/rooms?page=${page}&limit=${limit}`);
  }

  async adminDeleteRoom(id: string) {
    return this.request<{ message: string }>(`/admin/rooms/${id}`, {
      method: 'DELETE',
    });
  }

  async adminGetStats() {
    return this.request<AdminStats>('/admin/stats');
  }

  async adminGetLogs(page = 1, limit = 50) {
    return this.request<{ logs: AdminLog[]; total: number; page: number; total_pages: number }>(`/admin/logs?page=${page}&limit=${limit}`);
  }
}

// Types
export interface User {
  id: string;
  username: string;
  email: string;
  role: 'user' | 'admin';
  created_at: string;
}

export interface Pet {
  id: string;
  user_id: string;
  name: string;
  species: string;
  image_url: string;
  personality: Record<string, unknown>;
  stats: { hunger: number; happiness: number; energy: number; loyalty: number };
  appearance: Record<string, unknown>;
  memory: Array<{ content: string; timestamp: string; importance: number }>;
  level: number;
  experience: number;
  created_at: string;
}

export interface PetPublic {
  id: string;
  name: string;
  species: string;
  image_url: string;
  level: number;
  owner_name: string;
  owner_id: string;
  status: string;
  position_x: number;
  position_y: number;
}

export interface Room {
  id: string;
  owner_id: string;
  name: string;
  description: string;
  max_members: number;
  member_count: number;
  has_password: boolean;
  is_public: boolean;
  created_at: string;
}

export interface Friendship {
  id: string;
  user_id: string;
  friend_id: string;
  status: 'pending' | 'accepted' | 'blocked';
  created_at: string;
}

export interface Message {
  id: string;
  sender_id: string;
  room_id?: string;
  receiver_id?: string;
  content: string;
  message_type: string;
  created_at: string;
}

// Admin Types
export interface AdminUser {
  id: string;
  username: string;
  email: string;
  role: 'user' | 'admin';
  status: 'active' | 'banned' | 'suspended';
  ban_reason?: string;
  created_at: string;
  last_login?: string;
  pet_count: number;
  friend_count: number;
}

export interface AdminRoom {
  id: string;
  name: string;
  description: string;
  owner_id: string;
  owner_name: string;
  member_count: number;
  max_members: number;
  is_public: boolean;
  created_at: string;
  last_activity?: string;
}

export interface AdminStats {
  users: { total: number; active: number; banned: number; new_today: number };
  rooms: { total: number; active: number };
  messages: { total: number; today: number };
  pets: { total: number };
}

export interface AdminLog {
  id: string;
  admin_id: string;
  admin_name: string;
  action: string;
  target_type: 'user' | 'room' | 'system';
  target_id?: string;
  details: string;
  created_at: string;
}

export const api = new ApiClient();
