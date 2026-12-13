import dotenv from 'dotenv';
import { z } from 'zod';

dotenv.config();

const envSchema = z.object({
  PORT: z.coerce.number().default(3333),
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  DATABASE_URL: z.string().default('file:./dev.db'),
  JWT_SECRET: z.string().default('stacklab-dev-jwt-secret-do-not-use-in-production-2026'),
  JWT_EXPIRES_IN: z.string().default('7d'),
  CORS_ORIGIN: z.string().default('*'),
  UPLOAD_DIR: z.string().default('uploads'),
});

const parsed = envSchema.safeParse(process.env);

if (!parsed.success) {
  console.error('Invalid environment variables:', parsed.error.format());
  throw new Error('Invalid environment configuration');
}

const DEV_JWT_SECRET = 'stacklab-dev-jwt-secret-do-not-use-in-production-2026';

// Em produção, recusa subir com segredo padrão/curto ou CORS aberto (Art. 46 LGPD).
if (parsed.data.NODE_ENV === 'production') {
  const problems: string[] = [];
  if (parsed.data.JWT_SECRET === DEV_JWT_SECRET || parsed.data.JWT_SECRET.length < 32) {
    problems.push('JWT_SECRET deve ser definido com pelo menos 32 caracteres aleatórios');
  }
  if (parsed.data.CORS_ORIGIN.trim() === '*') {
    problems.push('CORS_ORIGIN não pode ser "*" em produção');
  }
  if (problems.length > 0) {
    throw new Error(`Configuração insegura para produção: ${problems.join('; ')}.`);
  }
}

export const env = parsed.data;
export default env;
