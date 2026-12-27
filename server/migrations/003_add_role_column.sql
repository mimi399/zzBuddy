-- 如果数据库已存在，运行此脚本添加 role 列。管理员由 cmd/seed 显式创建。

-- 1. 添加 role 列（如果不存在）
ALTER TABLE users ADD COLUMN IF NOT EXISTS role VARCHAR(20) DEFAULT 'user';

-- 2. 更新现有用户为普通用户
UPDATE users SET role = 'user' WHERE role IS NULL;

-- 3. 添加检查约束（如果不存在）
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'users_role_check'
    ) THEN
        ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (role IN ('user', 'admin'));
    END IF;
END $$;
