import Image from 'next/image';
import { useState } from 'react';
import { resolveAssetUrl, type Pet } from '@/lib/api';

const emojis = new Map([['fox', '🦊'], ['cat', '🐱'], ['dog', '🐶'], ['rabbit', '🐰']]);

export function PetAvatar({ pet, size }: {
  pet: Pick<Pet, 'name' | 'species' | 'image_url'>;
  size: number;
}) {
  const [failedUrl, setFailedUrl] = useState('');
  const src = resolveAssetUrl(pet.image_url);
  if (!src || failedUrl === src) {
    return <span role="img" aria-label={pet.name}>{emojis.get(pet.species) ?? '🐾'}</span>;
  }
  return (
    <Image
      unoptimized
      src={src}
      alt={pet.name}
      width={size}
      height={size}
      className="w-full h-full object-cover"
      onError={() => setFailedUrl(src)}
    />
  );
}
