import React, { useEffect, useRef, useState } from 'react';
import {
  Image,
  ImageStyle,
  StyleProp,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
  ViewStyle,
} from 'react-native';
import { ImageOff, RefreshCw } from 'lucide-react-native';
import {
  getPhotoStoragePath,
  resolvePhotoUri,
  signRdoPhotoPaths,
  PhotoInput,
} from '@/utils/rdoPhotoUtils';

// Tentativas automáticas de (re)assinar a URL de uma foto antes de exibir "indisponível".
const MAX_AUTO_SIGN_ATTEMPTS = 2;

export interface ResilientPhotoProps {
  photo: PhotoInput;
  index: number;
  testID?: string;
  style?: StyleProp<ImageStyle>;
  resizeMode?: 'cover' | 'contain' | 'stretch' | 'repeat' | 'center';
  accessibilityLabel?: string;
}

/**
 * Exibe exclusivamente a foto real registrada pelo operador.
 * Caso a URI esteja ausente, seja inválida ou falhe ao carregar, exibe um estado
 * explícito de indisponibilidade com opção de nova tentativa — sem jamais substituir
 * a foto enviada por imagens fictícias de estoque.
 */
export const ResilientPhoto: React.FC<ResilientPhotoProps> = ({
  photo,
  index,
  testID,
  style,
  resizeMode = 'cover',
  accessibilityLabel,
}) => {
  const [failedUri, setFailedUri] = useState<string | null>(null);
  const [retryCount, setRetryCount] = useState<number>(0);
  const [, setSignNonce] = useState<number>(0);
  const signAttemptsRef = useRef<number>(0);
  const resolved = resolvePhotoUri(photo, index);
  const storagePath = getPhotoStoragePath(photo);
  const hasError = !resolved || failedUri === resolved;

  // Bucket privado: sem URL assinada em cache, ou URL assinada vencida (erro ao carregar),
  // gera uma nova assinatura sob demanda.
  useEffect(() => {
    if (!storagePath || !hasError) return;
    if (signAttemptsRef.current >= MAX_AUTO_SIGN_ATTEMPTS) return;
    signAttemptsRef.current += 1;
    let cancelled = false;
    signRdoPhotoPaths([storagePath], { force: Boolean(resolved) && failedUri === resolved })
      .then((signed) => {
        if (!cancelled && signed.get(storagePath)) {
          setFailedUri(null);
          setSignNonce((n) => n + 1);
        }
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, [storagePath, hasError, resolved, failedUri, retryCount]);

  if (hasError) {
    return (
      <View
        testID={testID ? `${testID}-unavailable` : undefined}
        accessibilityRole="text"
        accessibilityLabel={
          accessibilityLabel
            ? `${accessibilityLabel} — Foto indisponível`
            : 'Foto indisponível'
        }
        style={[styles.unavailableBox, style as StyleProp<ViewStyle>]}
      >
        <ImageOff size={28} color="#64748B" />
        <Text style={styles.unavailableTitle}>Foto indisponível</Text>
        <Text style={styles.unavailableSubtitle}>
          {resolved
            ? 'Não foi possível carregar a imagem enviada.'
            : 'Nenhuma imagem válida registrada para esta foto.'}
        </Text>
        {(Boolean(resolved) || Boolean(storagePath)) && (
          <TouchableOpacity
            style={styles.retryButton}
            onPress={() => {
              signAttemptsRef.current = 0;
              setFailedUri(null);
              setRetryCount((prev) => prev + 1);
            }}
            accessibilityRole="button"
            accessibilityLabel="Tentar carregar foto novamente"
          >
            <RefreshCw size={12} color="#0B2240" />
            <Text style={styles.retryText}>Tentar novamente</Text>
          </TouchableOpacity>
        )}
      </View>
    );
  }

  return (
    <Image
      key={`${resolved}-${retryCount}`}
      testID={testID}
      accessibilityRole="image"
      accessibilityLabel={accessibilityLabel}
      source={{ uri: resolved }}
      onError={() => {
        setFailedUri(resolved);
      }}
      style={style}
      resizeMode={resizeMode}
    />
  );
};

const styles = StyleSheet.create({
  unavailableBox: {
    backgroundColor: '#F1F5F9',
    borderWidth: 1,
    borderColor: '#CBD5E1',
    borderRadius: 8,
    alignItems: 'center',
    justifyContent: 'center',
    padding: 16,
    minHeight: 140,
    gap: 6,
  },
  unavailableTitle: {
    fontSize: 13,
    fontWeight: '700',
    color: '#334155',
    marginTop: 4,
  },
  unavailableSubtitle: {
    fontSize: 11,
    color: '#64748B',
    textAlign: 'center',
  },
  retryButton: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 5,
    marginTop: 6,
    paddingHorizontal: 10,
    paddingVertical: 5,
    borderRadius: 6,
    backgroundColor: '#E2E8F0',
  },
  retryText: {
    fontSize: 11,
    fontWeight: '600',
    color: '#0B2240',
  },
});
