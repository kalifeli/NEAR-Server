import 'dart:typed_data';

Float32List decodePcmFloat32(Uint8List bytes){
    if(bytes.isEmpty || bytes.length % 4 != 0){
      throw FormatException("Chunk PCM non valido");
    }

    final data = ByteData.sublistView(bytes);

    final samples = Float32List(bytes.length ~/ 4);

    for(int i = 0; i < samples.length; i++){
      // Ricostruiamo il numero associato al campione di 4 byte
      final sample = data.getFloat32(i*4, Endian.little);

      if(!sample.isFinite || sample < -1 || sample > 1){
        throw FormatException('Campione PCM non valido');
      }

      samples[i] = sample;
    }

    return samples;
  }