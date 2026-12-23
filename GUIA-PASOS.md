# Guía paso a paso – Agente de Políticas de RRHH (TechNova)

Esta guía es para vos, Federico. Ya configuraste y probaste el proyecto en tu n8n; esta versión sirve para volver a armarlo desde cero (por ejemplo, en otra instancia) o para que otra persona lo reproduzca. El workflow, el README, la base de conocimiento y las pruebas ya están armados.

> **Un solo workflow:** todo el proyecto está en `workflow-agente-rrhh.json`, que incluye el agente Nova y la ingesta de documentos a Supabase. Es la versión exportada de tu n8n después de las pruebas, con tu email, el ID de la planilla y el ID de la carpeta de Drive reemplazados por `PEGAR_AQUI_...`.

> Versión de n8n: el workflow se armó y probó en **n8n 2.46.4**, y el archivo se probó importando también en 1.123.111. Si tu n8n es anterior a 1.100, actualizalo antes de importar.

---

## 1. Crear la cuenta y el proyecto en Supabase

1. Entrá a <https://supabase.com> → **Start your project** → registrate (podés usar tu cuenta de GitHub o Google).
2. Creá una organización si te la pide (plan **Free**).
3. **New project**:
   - Name: `technova-rrhh`
   - Database password: generala y guardala (no hace falta para n8n, pero sí para administrar la base).
   - Region: la más cercana (por ejemplo, *South America (São Paulo)*).
4. Esperá unos minutos a que el proyecto se cree.

### Ejecutar (o volver a ejecutar) el script SQL

> **Ya creaste el proyecto y ejecutaste el `setup.sql` anterior (1536 dimensiones).** Ahora los embeddings son de Gemini y tienen **3072 dimensiones**, así que hay que **volver a ejecutar el nuevo `supabase/setup.sql`**. El script borra la tabla `documents` y la función `match_documents` si existen y las crea de nuevo con 3072 dimensiones. Se puede ejecutar varias veces.

5. En el menú lateral, abrí **SQL Editor** → **New query**.
6. Pegá todo el contenido del nuevo `supabase/setup.sql` y hacé clic en **Run** (si Supabase avisa que la consulta borra datos, confirmá: solo se borra la tabla `documents`).
7. Verificá en **Table Editor** que exista la tabla `documents`. Para confirmar la dimensión:
   ```sql
   select atttypmod as dimensiones from pg_attribute
   where attrelid = 'public.documents'::regclass and attname = 'embedding';
   ```
   Tiene que dar **3072**.
8. Si ya habías cargado documentos con la ingesta, volvé a ejecutarla después (paso 6).

### Datos para la credencial de n8n

- **Project URL**: botón **Connect** (arriba) o **Project Settings → Data API / API**. Tiene la forma `https://xxxxxxxx.supabase.co`.
- ⚠️ En la credencial de n8n, el **Host** tiene que ser solo `https://<ref>.supabase.co`, **sin** `/rest/v1` al final.
- **Service role key**: **Project Settings → API Keys**. En proyectos nuevos puede aparecer como **Secret key** (`sb_secret_...`) dentro de la pestaña de claves; en otros, en **Legacy API keys → service_role**. Es una clave secreta: **no la subas a GitHub**.

---

## 2. API key de Google Gemini

Ya tenés una cuenta de Google Gemini (PaLM) API en n8n. Si necesitás crear la credencial de nuevo:

1. Entrá a <https://aistudio.google.com/apikey> con tu cuenta de Google → **Create API key** (plan gratuito).
2. Guardala en un lugar seguro. **No la subas a GitHub.**
3. En n8n: **Credentials → Create credential → Google Gemini(PaLM) Api**:
   - **Host**: `https://generativelanguage.googleapis.com` (es el valor por defecto).
   - **API Key**: tu clave de Google AI Studio.
   - Nombre sugerido: `Google Gemini - TechNova`.
4. Si en algún nodo de Gemini el modelo no aparece o da error "model not found", abrí el nodo y elegí de la lista un modelo **Flash** o **Flash-Lite** actual (`gemini-3.5-flash-lite` es el configurado). Para embeddings, elegí `models/gemini-embedding-001`.

## 3. Credenciales de Google para n8n local (OAuth2)

Como tu n8n corre en tu computadora, hay que crear tus propias credenciales OAuth en Google Cloud.

1. Entrá a <https://console.cloud.google.com> y creá un proyecto (por ejemplo, `technova-rrhh-n8n`).
2. **APIs & Services → Library**: habilitá estas tres APIs:
   - **Gmail API**
   - **Google Sheets API**
   - **Google Drive API**
3. **APIs & Services → OAuth consent screen** (en la consola nueva puede llamarse **Google Auth Platform**):
   - User type: **External**.
   - Completá nombre de la app y tu email.
   - Dejá la app en modo **Testing** y, en **Test users / Audience**, agregá tu cuenta de Google como usuario de prueba.
4. **APIs & Services → Credentials → Create credentials → OAuth client ID**:
   - Application type: **Web application**.
   - **Authorized redirect URIs**: `http://localhost:5678/rest/oauth2-credential/callback`
     (es la URL que n8n muestra en la ventana de la credencial, en *OAuth Redirect URL*; si usás otro puerto, copiá la que muestre n8n).
   - Copiá el **Client ID** y el **Client Secret**.
5. En n8n, creá las credenciales y en cada una pegá Client ID y Client Secret, y hacé clic en **Sign in with Google**:
   - **Gmail OAuth2 API** → `Gmail - TechNova`
   - **Google Sheets OAuth2 API** → `Google Sheets - TechNova`
   - **Google Drive OAuth2 API** → `Google Drive - TechNova` (solo si vas a cargar los documentos desde Drive)
   
   Si Google muestra "Google hasn't verified this app", es normal en modo Testing: **Continue**.
6. **Supabase** en n8n: **ya está hecho.** Solo revisá que el **Host** sea solo `https://<ref>.supabase.co`, sin `/rest/v1`.

---

## 4. Preparar la planilla de Google Sheets

Creá una planilla (por ejemplo, `TechNova RRHH - Consultas`) con dos pestañas y estos encabezados **exactos** en la fila 1:

**Pestaña `Consultas Pendientes`**

| nombre | email | consulta | estado | decision | respuesta | procesado_en |
|---|---|---|---|---|---|---|

**Pestaña `Registro`**

| fecha | origen | nombre | email | consulta | decision | motivo | fuentes | confianza | validacion | respuesta |
|---|---|---|---|---|---|---|---|---|---|---|

El **ID de la planilla** es la parte de la URL entre `/d/` y `/edit`.

---

## 5. Importar el workflow

1. En n8n: **Create workflow** → menú **⋯** (arriba a la derecha) → **Import from File…** → elegí `workflow-agente-rrhh.json`. Incluye el agente y la ingesta. En n8n aparece con el nombre *TechNova - Ingesta de documentos RRHH a Supabase (embeddings por HTTP)*; si querés, cambiale el nombre.
2. En cada nodo que use credenciales, abrilo y seleccioná la credencial correspondiente. Los nodos vienen con los nombres *Google Gemini(PaLM) Api account*, *Supabase account*, *Gmail account*, *Google Sheets account* y *Google Drive account*; si tus credenciales tienen otro nombre, elegí la tuya en cada nodo.
3. Reemplazá los textos `PEGAR_AQUI_...`:
   - En los 5 nodos de **Google Sheets**: `PEGAR_AQUI_ID_DE_LA_PLANILLA` → ID de tu planilla. Revisá que la pestaña elegida sea la correcta.
   - En **Gmail - Escalar a RRHH**: `PEGAR_AQUI_EMAIL_RRHH` → un email tuyo (para la demo).
   - En **Gmail - Avisar al equipo técnico**: `PEGAR_AQUI_EMAIL_EQUIPO_TECNICO` → un email tuyo.
   - En **Drive - Listar documentos de RRHH1**: `PEGAR_AQUI_ID_CARPETA_DRIVE` → ID de la carpeta (si usás Drive).
4. Recomendado: en **Settings** del workflow, elegí `America/Montevideo` en **Timezone** (la instancia usa por defecto `America/New_York`).

---

## 6. Cargar los documentos en Supabase (ingesta)

La ingesta está dentro del mismo `workflow-agente-rrhh.json`. Llama directo a la API de Gemini con un nodo HTTP Request (un fragmento por pedido), porque el nodo *Embeddings Google Gemini* devolvía vectores vacíos. La rama vieja con ese nodo sigue en el canvas, sin uso: no la ejecutes.

1. Revisá que **Gemini - Generar embedding (HTTP)** tenga en **Authentication** la opción *Predefined Credential Type* → *Google Gemini(PaLM) Api* con tu credencial de Gemini, y que **Supabase - Guardar fragmentos** tenga la credencial de Supabase.
2. Si es una recarga, en Supabase ejecutá `truncate table public.documents restart identity;` para empezar de cero.
3. Elegí una opción:
   - **Opción A – Google Drive:** subí los 6 archivos `.md` de `knowledge-base/` a una carpeta de Drive, pegá el ID de la carpeta en **Drive - Listar documentos de RRHH1** y ejecutá desde **Ejecutar ingesta desde Drive**.
   - **Opción B – Sin Drive:** abrí el nodo **Subir documentos manualmente1**, abrí su **Test URL**, seleccioná los 6 archivos `.md` y enviá el formulario. Esta ingesta acepta `.md` y `.txt` (no PDF).
   
   Manda un fragmento por pedido, con una pausa de 700 ms entre pedidos, así que con unos 18 fragmentos tarda menos de un minuto.
4. Abrí **Gemini - Generar embedding (HTTP)**: cada salida tiene que tener `embedding.values` con números. **Validar embeddings** corta con un mensaje si algún vector no tiene 3072 dimensiones.
5. Verificá en Supabase (SQL Editor): `select count(*) from public.documents;` → con los 6 documentos, alrededor de 18.

---

## 7. Probar

### Webhook desde tu computadora

- **URL de prueba:** `http://localhost:5678/webhook-test/consulta-rrhh`. Funciona solo después de hacer clic en **Execute workflow** / **Listen for test event** en el editor, y atiende **una** llamada por clic.
- **URL de producción:** `http://localhost:5678/webhook/consulta-rrhh`. Funciona solo con el workflow **activo**.

Ejemplo (prueba):

```bash
curl -X POST http://localhost:5678/webhook-test/consulta-rrhh \
  -H "Content-Type: application/json" \
  -d '{"nombre":"Lucía","email":"TU_EMAIL","consulta":"Trabajo en TechNova hace 6 años. ¿Cuántos días de vacaciones me corresponden por año?"}'
```

Todos los casos están en `pruebas/pruebas-webhook.sh` (cambiá `PEGAR_AQUI_TU_EMAIL` por tu email) y la tabla de resultados esperados en `pruebas/casos-de-prueba.md`.

> Nota: en Windows, si usás PowerShell o CMD, las comillas del JSON cambian. Lo más simple es usar **Git Bash** o probar con la herramienta que prefieras (Postman, etc.).

### Google Sheets

Cargá las filas de ejemplo de `pruebas/casos-de-prueba.md` en `Consultas Pendientes` (con `estado` vacío o `pendiente`; si lo dejás vacío, también se toma como pendiente) y esperá la ejecución programada, cada 15 minutos con el workflow activo, o ejecutá el workflow manualmente. Cada ejecución procesa como máximo 3 filas pendientes (para no superar el límite por minuto del plan gratuito de Gemini); si cargás más, volvé a ejecutar. Revisá que las filas queden `procesado` y que una segunda ejecución no las repita.

### Qué revisar en cada prueba

- La respuesta del webhook (`decision`, `respuesta`, `fuentes`).
- Los emails recibidos.
- Si aparece un error `429` de Gemini, esperá un minuto y volvé a probar: el flujo reintenta solo y, si sigue fallando, escala a RRHH.
- La pestaña `Registro`.
- En el editor, abrí el nodo **Supabase Vector Store** dentro de la ejecución del agente (pestaña de logs del agente) para ver que consultó la herramienta.

---

## 8. Capturas de pantalla

Guardá en `capturas/` (PNG), con estos nombres exactos, porque el README los referencia:

1. `01-canvas.png` – el canvas completo del workflow (con las sticky notes visibles).
2. `02-ejecucion-exitosa.png` – una ejecución exitosa abierta desde **Executions**, con los nodos en verde (por ejemplo, la de la planilla).
3. `03-mail-recibido.png` – un email de respuesta recibido.
4. `04-registro-sheets.png` – la pestaña `Registro` con las filas de las pruebas.
5. `05-ejecucion-webhook-sheets.png` – una ejecución exitosa disparada por el webhook o por la planilla, abierta desde **Executions**, con los nodos en verde.
6. `06-ejecucion-error-trigger.png` – la ejecución del Error Trigger (por ejemplo la #190) con "Error Trigger" y "Gmail - Avisar al equipo técnico" en verde.
7. `07-email-error-trigger.png` – el email de alerta que llegó desde el Error Trigger.

El README ya las muestra así:

```markdown
![Canvas del workflow](capturas/01-canvas.png)
```

Si falta alguna, el README muestra el texto alternativo y un ícono de imagen rota.

---

## 9. Exportar y revisar que no haya claves

1. El `workflow-agente-rrhh.json` del repositorio ya es el exportado de tu n8n después de las pruebas. Si volvés a cambiar algo en n8n, exportalo de nuevo (menú **⋯** → **Download**) y reemplazá los datos personales por `PEGAR_AQUI_...` antes de subirlo.
2. Abrí los `.json` con un editor de texto y buscá: `sk-`, `AIza`, `sb_secret`, `eyJ`, `service_role`, `apiKey`, `password`. No debería aparecer ninguna clave: n8n solo guarda el nombre y el ID de la credencial, pero conviene revisarlo.
3. Revisá también que no queden tu email, el ID de la planilla ni el ID de la carpeta de Drive.

---

## 10. Subir a GitHub (desde la web)

1. En <https://github.com> → **New repository** → nombre por ejemplo `agente-rrhh-technova-n8n` → **Public** → marcá **Add a README file** → **Create repository**.
2. **Add file → Upload files** → arrastrá todos los archivos y carpetas (`README.md` reemplaza al README vacío que crea GitHub; confirmá el cambio) → **Commit changes**.
   - Si la web no te deja subir carpetas, subí primero los archivos sueltos y después arrastrá las carpetas (`capturas/`, `knowledge-base/`, `pruebas/`, `supabase/`) a la página de subida.
3. La tabla de resultados de `pruebas/casos-de-prueba.md` ya está completa con las pruebas reales.
4. Copiá la URL del repositorio y entregala en el campus.

---

## Checklist final

- [ ] Proyecto de Supabase creado y **nuevo** `setup.sql` (3072 dimensiones) ejecutado
- [ ] Credenciales de Google Gemini, Supabase (ya hecha, revisar Host) y Google OAuth2 configuradas en n8n
- [ ] Planilla con las pestañas `Consultas Pendientes` y `Registro`
- [x] Workflow importado y `PEGAR_AQUI_...` reemplazados
- [x] Documentos cargados en Supabase (18 fragmentos)
- [x] Pruebas del webhook y de Sheets ejecutadas y registradas
- [ ] Capturas guardadas en `capturas/` y referenciadas en el README
- [x] Workflow exportado desde tu n8n y revisado sin claves
- [ ] Repositorio público en GitHub y URL entregada
