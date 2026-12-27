// WebSocket Client for zzBuddy Server

import { api, getDefaultWsUrl } from './api';

type MessageHandler = (type: string, payload: Record<string, unknown>) => void;

export class WSClient {
  private ws: WebSocket | null = null;
  private url: string;
  private handlers: Map<string, Set<MessageHandler>> = new Map();
  private reconnectAttempts = 0;
  private maxReconnectAttempts = 5;
  private reconnectDelay = 3000;
  private connectionPromise: Promise<void> | null = null;
  private cancelConnection: (() => void) | null = null;
  private reconnectTimer: ReturnType<typeof setTimeout> | null = null;

  constructor(url?: string) {
    this.url = url || getDefaultWsUrl();
  }

  connect(): Promise<void> {
    if (this.getConnectionStatus()) return Promise.resolve();
    if (this.connectionPromise) return this.connectionPromise;
    if (this.reconnectTimer !== null) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }

    const token = api.getToken();
    if (!token) return Promise.reject(new Error('Sign in to connect'));
    let socket: WebSocket;
    try {
      const url = new URL(this.url, window.location.href);
      url.searchParams.set('token', token);
      socket = new WebSocket(url);
    } catch {
      return Promise.reject(new Error('WebSocket unavailable'));
    }

    this.ws = socket;
    this.connectionPromise = new Promise<void>((resolve, reject) => {
      // React may mount a replacement while the previous socket is closing.
      // Only the current socket can dispatch messages or schedule retries.
      const finish = (reason: string, retry: boolean, code?: number) => {
        if (this.ws !== socket) return;
        clearTimeout(timeout);
        this.ws = null;
        this.connectionPromise = null;
        this.cancelConnection = null;
        reject(new Error(reason || 'WebSocket closed'));
        if (retry) {
          this.tryReconnect();
          this.emit('disconnected', { code, reason });
        }
      };
      const timeout = setTimeout(() => {
        finish('Connection timeout', true);
        socket.close();
      }, 10000);
      this.cancelConnection = () => {
        finish('Client disconnect', false);
        socket.close(1000, 'Client disconnect');
      };
      socket.onopen = () => {
        if (this.ws !== socket) return;
        clearTimeout(timeout);
        this.reconnectAttempts = 0;
        this.connectionPromise = null;
        resolve();
        this.emit('connected', {});
      };
      socket.onclose = event => finish(event.reason, true, event.code);
      socket.onerror = () => {
        finish('WebSocket connection failed', true);
        socket.close();
      };
      socket.onmessage = event => {
        if (this.ws !== socket) return;
        let data;
        try {
          data = JSON.parse(event.data);
        } catch {
          return;
        }
        if (typeof data?.type === 'string') this.emit(data.type, data.payload || {});
      };
    });
    return this.connectionPromise;
  }

  disconnect() {
    if (this.reconnectTimer !== null) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
    this.reconnectAttempts = 0;
    this.cancelConnection?.();
  }

  private tryReconnect() {
    if (this.reconnectTimer !== null || this.reconnectAttempts >= this.maxReconnectAttempts) return;
    this.reconnectAttempts++;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      this.connect().catch(() => {
        // The socket's error/close handler schedules the next bounded retry.
      });
    }, this.reconnectDelay);
  }

  send(type: string, payload: Record<string, unknown> = {}) {
    if (!this.ws || this.ws.readyState !== WebSocket.OPEN) {
      console.warn('[WS] Cannot send - not connected');
      return false;
    }

    try {
      this.ws.send(JSON.stringify({ type, payload }));
      return true;
    } catch (error) {
      console.error('[WS] Send error:', error);
      return false;
    }
  }

  on(type: string, handler: MessageHandler) {
    if (!this.handlers.has(type)) {
      this.handlers.set(type, new Set());
    }
    this.handlers.get(type)!.add(handler);
  }

  off(type: string, handler: MessageHandler) {
    const handlers = this.handlers.get(type);
    if (handlers) {
      handlers.delete(handler);
    }
  }

  private emit(type: string, payload: Record<string, unknown>) {
    const handlers = this.handlers.get(type);
    if (handlers) {
      handlers.forEach((handler) => handler(type, payload));
    }
  }

  getConnectionStatus(): boolean {
    return this.ws !== null && this.ws.readyState === WebSocket.OPEN;
  }

  // Plaza methods
  joinPlaza(petData: { pet_id: string; pet_name: string; position_x?: number; position_y?: number }) {
    return this.send('plaza:join', petData);
  }

  leavePlaza() {
    return this.send('plaza:leave', {});
  }

  sendPlazaChat(content: string) {
    return this.send('plaza:chat', { content });
  }

  sendPetAction(action: string, targetId?: string, data?: Record<string, unknown>) {
    return this.send('pet:action', { action, target_id: targetId, data });
  }

  updatePetPosition(x: number, y: number, status = 'idle') {
    return this.send('pet:update', { position_x: x, position_y: y, status });
  }

  // Room methods
  joinRoom(roomId: string) {
    return this.send('room:join', { room_id: roomId });
  }

  leaveRoom() {
    return this.send('room:leave', {});
  }

  sendRoomChat(content: string) {
    return this.send('room:chat', { content });
  }

  // Private chat
  sendPrivateChat(targetUserId: string, content: string) {
    return this.send('private:chat', { target_user_id: targetUserId, content });
  }
}

export const wsClient = new WSClient();
