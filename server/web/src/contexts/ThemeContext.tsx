'use client';

import {
  createContext,
  useContext,
  useCallback,
  useEffect,
  useSyncExternalStore,
  ReactNode,
  memo,
  useState,
} from 'react';

type Theme = 'dark' | 'light' | 'sunset' | 'ocean';

interface ThemeContextType {
  theme: Theme;
  setTheme: (theme: Theme) => void;
  themes: { value: Theme; label: string; icon: string }[];
}

const THEMES: { value: Theme; label: string; icon: string }[] = [
  { value: 'dark', label: '深邃', icon: '🌙' },
  { value: 'light', label: '明亮', icon: '☀️' },
  { value: 'sunset', label: '日落', icon: '🌅' },
  { value: 'ocean', label: '海洋', icon: '🌊' },
];

const THEME_STORAGE_KEY = 'ccbuddy-theme';

// Tiny external store for the theme so SSR/hydration stays consistent while
// localStorage is read without calling setState synchronously in an effect.
let currentTheme: Theme | null = null;
const listeners = new Set<() => void>();

function isTheme(value: string | null): value is Theme {
  return value !== null && THEMES.some((t) => t.value === value);
}

function getClientTheme(): Theme {
  if (currentTheme) return currentTheme;
  let saved: string | null = null;
  try {
    saved = localStorage.getItem(THEME_STORAGE_KEY);
  } catch {
    saved = null;
  }
  currentTheme = isTheme(saved) ? saved : 'dark';
  return currentTheme;
}

function getServerTheme(): Theme {
  return 'dark';
}

function subscribeTheme(callback: () => void) {
  listeners.add(callback);
  return () => {
    listeners.delete(callback);
  };
}

function applyThemeToDom(theme: Theme) {
  if (typeof document !== 'undefined') {
    document.documentElement.setAttribute('data-theme', theme);
  }
}

const ThemeContext = createContext<ThemeContextType | null>(null);

export function ThemeProvider({ children }: { children: ReactNode }) {
  const theme = useSyncExternalStore(subscribeTheme, getClientTheme, getServerTheme);

  useEffect(() => {
    applyThemeToDom(theme);
  }, [theme]);

  const setTheme = useCallback((newTheme: Theme) => {
    currentTheme = newTheme;
    try {
      localStorage.setItem(THEME_STORAGE_KEY, newTheme);
    } catch {
      // Ignore storage failures (private mode etc.)
    }
    applyThemeToDom(newTheme);
    listeners.forEach((listener) => listener());
  }, []);

  return (
    <ThemeContext.Provider value={{ theme, setTheme, themes: THEMES }}>
      {children}
    </ThemeContext.Provider>
  );
}

export function useTheme() {
  const ctx = useContext(ThemeContext);
  if (!ctx) throw new Error('useTheme must be used within ThemeProvider');
  return ctx;
}

// 主题切换按钮组件
export const ThemeToggle = memo(function ThemeToggle({
  collapsed = false,
  showLabel = true,
}: {
  collapsed?: boolean;
  showLabel?: boolean;
}) {
  const { theme, setTheme, themes } = useTheme();
  const [show, setShow] = useState(false);

  const current = themes.find(t => t.value === theme) || themes[0];

  return (
    <div className="relative">
      <button
        onClick={() => setShow(!show)}
        className={`w-full flex items-center gap-2 px-2.5 py-1.5 rounded-lg bg-[var(--input-bg)] hover:bg-[var(--card-bg-alt)] text-[var(--text-muted)] hover:text-white transition-colors text-sm ${collapsed ? 'justify-center' : ''}`}
        title={collapsed ? current.label : undefined}
      >
        <span className="text-base">{current.icon}</span>
        {showLabel && !collapsed && <span>{current.label}</span>}
      </button>
      {show && (
        <>
          <div className="fixed inset-0 z-40" onClick={() => setShow(false)} />
          <div
            className={`absolute bottom-full mb-1 ${collapsed ? 'left-14 w-32' : 'left-0 w-full'} rounded-lg shadow-lg overflow-hidden z-50`}
            style={{ background: 'var(--card-bg)', border: '1px solid var(--border-color)' }}
          >
            {themes.map((t) => (
              <button
                key={t.value}
                onClick={() => { setTheme(t.value); setShow(false); }}
                className={`w-full flex items-center gap-2 px-2.5 py-1.5 text-sm transition-colors ${
                  theme === t.value
                    ? 'text-white'
                    : 'text-[var(--text-muted)] hover:bg-white/5'
                }`}
                style={theme === t.value ? { background: 'var(--accent-primary)' } : {}}
              >
                <span>{t.icon}</span>
                <span>{t.label}</span>
              </button>
            ))}
          </div>
        </>
      )}
    </div>
  );
});
