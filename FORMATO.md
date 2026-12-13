# Notas del formato de guardado

Estas notas describen el conocimiento parcial usado por el conversor. Los offsets están expresados en bytes desde el principio del archivo interno. Los intervalos incluyen el inicio y excluyen el final.

## Archivos

- PS2 SLES-54841, versión 85, archivo interno de 1617 bytes y campos numéricos little endian.
- CrashRecomp, versión 83, archivo interno de 1509 bytes y campos numéricos big endian.
- Cabecera de la ranura del port de 308 bytes, con texto de presentación UTF-16 big endian y nombre de archivo ASCII.

## Correspondencias implementadas

| PS2 | Port | Tratamiento |
| --- | --- | --- |
| 12–14 | 16–18 | Invertir los dos bytes |
| 14–20 | 18–24 | Copiar |
| 20–52 | 24–56 | Nombre ASCII, entre 1 y 5 caracteres alfanuméricos |
| 52–56 | 56–60 | Invertir los cuatro bytes |
| 56–60 | 60–64 y 1128–1132 | Identificador repetido, invertir bytes |
| 136–1020 | 132–1016 | Invertir cada palabra de cuatro bytes |
| 1108–1424 | 1132–1448 | Invertir cada palabra de cuatro bytes |
| 1428–1484 | 1452–1508 | Invertir cada palabra de cuatro bytes |

Después de copiar, se restablece **932–936 del port a cero**. En la muestra problemática, el valor importado era 4. Mantenerlo impedía que Crash se desplazara después de la cinemática del episodio 3. Cambiar únicamente ese campo a cero permitió movimiento y salto con la misma partida. Su significado exacto sigue pendiente de identificar. La corrección es empírica.

El resto del archivo conserva los valores de la referencia. Las tablas contienen información de progreso y contadores, pero las correspondencias semánticas completas siguen en investigación.

## Lectura de la tarjeta

Se reconoce la firma Sony PS2 Memory Card Format. La cabecera describe páginas, clústeres, bloques de índices indirectos y tablas FAT. El lector elimina los bytes adicionales de corrección de errores cuando están presentes, recorre las cadenas FAT y busca los archivos internos compatibles. La lista de índices indirectos debe resolverse antes de interpretar las entradas FAT.

## Mejoras pendientes

- Identificar el campo 932–936 y su relación con los modos de juego.
- Verificar coleccionables, estadísticas y puntos de control.
- Añadir muestras de otras regiones y versiones con autorización de sus propietarios.
- Unificar o comprobar automáticamente la lógica PowerShell y Python.
- Mejorar la recuperación ante errores durante la escritura del par de archivos de una ranura.
