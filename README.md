# Crash of the Titans — Conversor de partidas

Convierte partidas de **Crash of the Titans para PS2** a guardados del port **CrashRecomp** en Windows. Incluye un asistente visual que se abre con doble clic y herramientas de Python para desarrollo.

Proyecto experimental y comunitario, gratuito y modificable bajo la licencia MIT. Las contribuciones para ampliar la compatibilidad y mejorar la conversión son bienvenidas.

## Uso en Windows

1. Descarga este repositorio desde **Code → Download ZIP** y extrae todos los archivos.
2. Cierra PCSX2 y CrashRecomp. Conserva una copia de tus guardados.
3. Abre **Iniciar Conversor COTT.bat**. Mantén el archivo BAT y `Conversor COTT.ps1` juntos.
4. Selecciona tu tarjeta virtual de PCSX2, por ejemplo `Mcd001.ps2`.
5. Elige la partida encontrada dentro de la tarjeta.
6. Selecciona la carpeta de guardados de CrashRecomp. El asistente busca la ubicación habitual automáticamente. Debe contener al menos una partida creada por el port para usarla como referencia.
7. Elige una ranura libre y pulsa **Convertir y guardar**.
8. Abre el juego y selecciona **Cargar partida → la ranura elegida → Continuar historia**.

El asistente usa Windows PowerShell 5.1 y Windows Forms, incluidos en Windows 10/11. No requiere instalar Python. Lee la tarjeta original y escribe el resultado en la carpeta del port. Solicita confirmación y hace una copia de seguridad cuando el destino ya está ocupado.

La ubicación habitual de los guardados se puede pegar en el Explorador de archivos como `%LOCALAPPDATA%\Programs\Crash of the Titans\userdata\content\B13EBABEBABEBABE\565507E4\00000001`. Cada ranura contiene un archivo interno con el mismo nombre y una cabecera `.header` situada junto a la carpeta de la ranura.

## Compatibilidad y límites

| Origen | Destino |
| --- | --- |
| PS2 europeo SLES-54841, guardado versión 85 | CrashRecomp, guardado versión 83 |
| Archivos internos BESLES-54841-C1 y C2 en tarjeta virtual estándar .ps2 | Ranuras 1 a 5 |

Se ha comprobado la lectura de dos partidas de muestra y la continuación de una de ellas en el episodio 3, incluyendo movimiento y salto después de la cinemática, con remaster y resolución 4K activados.

La conversión sigue siendo parcial. Algunos campos conservan los valores de la partida de referencia del port. Falta comprobar todos los coleccionables, estadísticas, episodios y puntos de control. Otras regiones, formatos y juegos requieren investigación adicional. La validación del formato no garantiza compatibilidad completa de todos los campos.

El paquete contiene código y documentación. Los usuarios aportan sus propias tarjetas y su propio guardado de referencia. Crash of the Titans y CrashRecomp pertenecen a sus respectivos titulares y autores. Este proyecto es independiente.

## Desarrollo

- `Conversor COTT.ps1` contiene el lector de tarjeta, la conversión y el asistente visual.
- `Iniciar Conversor COTT.bat` inicia el asistente con Windows PowerShell.
- `extraer_tarjeta.py` extrae los archivos de una tarjeta virtual.
- `convertir_partida.py` convierte un archivo interno extraído y crea una nueva carpeta de salida. Requiere Python 3.9 o posterior.
- `FORMATO.md` describe las correspondencias identificadas y el bloqueo de movimiento corregido.
- `CONTRIBUTING.md` explica cómo proponer mejoras y reportar problemas.

Ejemplo de uso manual desde una terminal con Python instalado, ajustando las rutas a tus archivos.

```powershell
python extraer_tarjeta.py "Mcd001.ps2" "tarjeta-extraida"
python convertir_partida.py "tarjeta-extraida/BESLES-54841-C1/BESLES-54841-C1" "guardados-port/CrashOTT GameSlot 1/CrashOTT GameSlot 1" "salida-nueva" --ranura 3
```

La cabecera de referencia debe estar junto a la carpeta de su ranura. La carpeta de salida del conversor de Python debe ser nueva.

## Licencia

MIT permite usar, estudiar, modificar y redistribuir el código, también con fines comerciales, conservando el aviso de licencia. Consulta `LICENSE` para el texto completo.
