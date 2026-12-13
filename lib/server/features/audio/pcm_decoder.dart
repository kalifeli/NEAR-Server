import 'dart:typed_data';

/// Decodes a binary message into little-endian float32 PCM samples.
///
/// Throws a [FormatException] if the message is empty, if its length is
/// not a multiple of 4 bytes, or if a sample is not a finite number
/// between -1 and 1.
Float32List decodePcmFloat32(Uint8List bytes){
    if(bytes.isEmpty || bytes.length % 4 != 0){
      throw FormatException("Chunk PCM non valido");
    }

    final data = ByteData.sublistView(bytes);

    final samples = Float32List(bytes.length ~/ 4);

    for(int i = 0; i < samples.length; i++){
      // Read the 4-byte sample as a little-endian float32.
      final sample = data.getFloat32(i*4, Endian.little);

      if(!sample.isFinite || sample < -1 || sample > 1){
        throw FormatException('Campione PCM non valido');
      }

      samples[i] = sample;
    }

    return samples;
  }