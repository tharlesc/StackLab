import { Router } from 'express';
import multer from 'multer';
import path from 'path';
import fs from 'fs';
import { photosController } from './photos.controller.js';

const uploadDir = path.join(process.cwd(), 'uploads', 'photos');
if (!fs.existsSync(uploadDir)) {
  fs.mkdirSync(uploadDir, { recursive: true });
}

// Extensão derivada do MIME validado, nunca do nome enviado pelo cliente:
// "foto.html" com Content-Type image/png seria servido como HTML em /uploads (XSS armazenado).
const MIME_TO_EXT: Record<string, string> = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'image/heic': '.heic',
  'image/heif': '.heif',
};

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => {
    cb(null, uploadDir);
  },
  filename: (_req, file, cb) => {
    const ext = MIME_TO_EXT[file.mimetype] ?? '.jpg';
    const uniqueSuffix = `${Date.now()}-${Math.round(Math.random() * 1e9)}`;
    cb(null, `photo-${uniqueSuffix}${ext}`);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 20 * 1024 * 1024, files: 1 }, // 20 MB max
  fileFilter: (_req, file, cb) => {
    if (Object.prototype.hasOwnProperty.call(MIME_TO_EXT, file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error('Apenas imagens JPEG, PNG, WEBP ou HEIC são permitidas.'));
    }
  },
});

const router = Router();

// Upload de fotos com marca d'água e metadados
router.post('/upload', upload.single('photo'), (req, res, next) =>
  photosController.upload(req, res, next),
);

// Obter detalhes de foto
router.get('/:id', (req, res, next) => photosController.getById(req, res, next));

export default router;

