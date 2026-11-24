MANTEN · Despliegue en Render

La carpeta public contiene la aplicación web compilada. La aplicación
usa la misma API y base de datos de Supabase que el APK.

Coloca render.yaml y public en la raíz de un repositorio privado.
En Render crea un Static Site conectado al repositorio. Configura
Build Command como echo "MANTEN web" y Publish Directory como public.
También puedes crear un Blueprint con el archivo render.yaml.

Prueba el enlace generado en una ventana privada y verifica el inicio
de sesión con una cuenta asignada de MANTEN.
