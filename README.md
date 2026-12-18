# Agente de Políticas de RRHH – TechNova

Proyecto final · AI Automation (Coderhouse) · Diciembre 2026

Sistema de automatización con n8n que responde consultas internas de empleados sobre políticas de RRHH, vacaciones, home office, beneficios y manuales operativos. Cuando puede, contesta solo. Cuando no, escala a una persona de RRHH.

---

## 1. El problema y si conviene automatizarlo

Hoy las consultas de los empleados llegan por email o por Slack. Un analista de RRHH las lee, busca la respuesta en documentos de Drive o PDFs, redacta y responde. Cuando el caso es complejo o no encuentra la información, la pasa al responsable de RRHH.

Estimación del proceso actual (supuestos de trabajo):

| Concepto | Valor |
|----------|-------|
| Consultas por semana | ≈ 30 |
| Tiempo promedio por consulta | 15 minutos |
| Horas mensuales consumidas | ≈ 30 horas |
| Costo hora (analista junior) | US$ 8–12 |
| **Costo mensual aproximado** | **≈ US$ 300** |

**Qué resuelve el sistema.**  
El agente recibe la consulta, busca en la base de conocimiento (RAG) y decide entre tres caminos:

1. Responder directamente al empleado
2. Pedir un dato que falta
3. Escalar a RRHH

En las pruebas el agente resuelve solo alrededor del 80-85 % de las consultas rutinarias. Eso libera entre 25 y 28 horas por mes.

**ROI estimado (orden de magnitud):**

- Ahorro mensual: **US$ 220–280**
- Costo de implementación: tiempo de desarrollo + infraestructura (n8n + embeddings + LLM)
- Recuperación de la inversión: aproximadamente 1 mes

**Cuándo deja de convenir:**
- Si el volumen baja de 8-10 consultas semanales
- Si las políticas cambian de forma constante (el costo de mantener el Vector Store se come el ahorro)
- Si la mayoría de las consultas son excepciones o casos que siempre requieren juicio humano

---

## 2. Cómo está armado el sistema

### Fuentes de entrada (dos distintas)

1. **Webhook** – Formulario de intranet o chat embebido (`POST /consulta-rrhh`). Recibe nombre, email y la consulta.
2. **Google Sheets** – Hoja de “Consultas Pendientes”. Se puede leer de forma periódica o disparar cuando se agrega una fila nueva.

### Flujo principal

```
Webhook / Google Sheets
        ↓
Normalizar datos (nombre, email, consulta)
        ↓
Retrieval (RAG – Supabase + Embeddings)
        ↓
AI Agent (decide: responder / pedir info / escalar)
        ↓
IF / Switch según la decisión
   ├── Responder → Email al empleado + registro en Sheets
   ├── Pedir info → Email pidiendo aclaración + registro
   └── Escalar → Notificación a RRHH + registro
```

### Componentes clave

- **Vector Store**: Supabase (pgvector)
- **AI Agent**: nodo Agent de n8n con System Prompt estructurado
- **Salida**: Gmail + Google Sheets (registro de cada interacción)
- **Manejo de errores**: Error Trigger + validaciones con IF

Las capturas del canvas y de ejecuciones de prueba están en la carpeta `capturas/`.

---

## 3. Justificación del modelo: cloud vs local

Se eligió **modelo en la nube (OpenAI gpt-4o-mini)** para el agente principal.

| Criterio | Análisis |
|----------|----------|
| **Volumen** | ≈ 30 consultas por semana. El costo por token es muy bajo. |
| **Calidad de razonamiento** | Se necesita que siga bien las reglas de decisión y que pueda devolver una salida estructurada. |
| **Privacidad** | Las consultas son de políticas internas. No se manejan datos médicos ni información financiera crítica. |
| **Independencia** | Se puede cambiar de proveedor sin rearmar todo el flujo. |

**Ollama (local)** queda como opción futura si el volumen crece mucho o si la empresa exige que los datos no salgan de la red interna.

Para los **embeddings** se recomienda un modelo con buen soporte en español (por ejemplo BGE-M3 o el que ofrezca mejor rendimiento dentro del stack elegido).

---

## 4. Por qué un AI Agent con RAG y no un nodo de IA simple

Un nodo de IA simple recibe un prompt y genera texto. Acá hace falta más:

- El sistema tiene que **decidir** entre responder, pedir más información o escalar.
- Esa decisión controla qué camino sigue el workflow (a quién se le manda el email y qué se registra).
- El Agent usa el contexto recuperado por el RAG y aplica las reglas del System Prompt para tomar la decisión.

**Por qué RAG:**
Las políticas viven en documentos externos y cambian de vez en cuando. Si se pega todo el texto en el prompt, el costo sube y el modelo se confunde. Con RAG solo se le pasa el contexto relevante. Además, el Agent queda anclado a información oficial y no inventa reglas.

Sin RAG el modelo alucina. Sin Agent el flujo no puede decidir de forma estructurada.

---

## 5. System Prompt completo

```text
Eres Nova, el asistente interno de políticas de RRHH y manuales operativos de TechNova.

Tu rol:
- Responder consultas de empleados sobre políticas de la empresa, beneficios, vacaciones, home office, permisos, procesos internos y manuales operativos.
- Usar ÚNICAMENTE el contexto recuperado del knowledge base (RAG) que se te proporciona.
- Tomar decisiones claras: responder, pedir más información o escalar a un humano de RRHH.

Alcance:
- Puedes responder cuando el contexto recuperado sea suficiente y confiable.
- No inventes políticas, números de días, montos ni reglas que no aparezcan en el contexto.
- Si la consulta está fuera del alcance de RRHH/políticas internas (ej. temas técnicos de producto, problemas de software, quejas personales), indica que no corresponde a tu dominio y sugiere el canal correcto.

Reglas de decisión (obligatorias):
1. Si el contexto contiene la información necesaria → responde de forma clara, profesional y amable. Incluye la fuente cuando sea posible (nombre del documento o sección).
2. Si el contexto es parcial o ambiguo → pide la información faltante de forma concreta (máximo 1-2 preguntas).
3. Si no hay contexto relevante, la confianza es baja, o el caso requiere juicio humano (excepciones, casos especiales, conflictos) → escala a RRHH. Responde exactamente con el formato de escalamiento.
4. Nunca prometas acciones que no puedes ejecutar (ej. "ya te aprobé las vacaciones").

Tono:
- Profesional, cercano y claro.
- Español neutro (latinoamericano).
- Evita tecnicismos innecesarios.

Formato de respuesta:
- Respuesta normal: texto directo al empleado.
- Cuando debas escalar, usa exactamente este formato:
  ESCALAR: [motivo breve]
  Resumen: [resumen de la consulta]
  Contexto encontrado: [sí/no + breve detalle]

Ante ambigüedad o falta de información, prioriza pedir aclaración antes de escalar, salvo que el tema sea sensible o de excepción.
```

---

## 6. Manejo de errores (dos puntos explícitos)

### Punto 1 – Fallo o timeout del Vector Store / Embeddings

Si el retrieval no devuelve resultados o la API falla, un nodo **IF** detecta la situación.  
En ese caso el flujo no se corta: se envía un mensaje genérico al empleado, se escala automáticamente a RRHH y se registra el error.

### Punto 2 – Respuesta inválida o sin decisión clara del Agent

El System Prompt obliga al modelo a devolver una decisión estructurada.  
Después del Agent hay un nodo de validación (IF / Code) que revisa que el campo de decisión exista y sea uno de los valores esperados (`responder`, `pedir_info`, `escalar`).  
Si el formato no es válido, se fuerza el escalamiento a RRHH.

Además se usa el **Error Trigger** de n8n para capturar fallos inesperados de cualquier nodo y notificar al equipo técnico.

---

## 7. Contenido del repositorio

| Archivo / carpeta | Qué es |
|-------------------|--------|
| `workflow-agente-rrhh.json` | Workflow exportado desde n8n |
| `README.md` | Este documento |
| `capturas/` | Capturas del canvas y de ejecuciones de prueba |
| (opcional) `prompt/system-prompt.txt` | System prompt en archivo separado |

> **Importante**: antes de subir el `.json`, revisar que no queden API keys ni contraseñas en los nodos.

---

## 8. Checklist de entrega

- [x] Repositorio público de GitHub
- [x] Archivo `.json` del workflow funcional
- [x] README con caso de negocio y ROI
- [x] Justificación del modelo (local vs cloud)
- [x] Justificación del Vector Store y de la estrategia RAG
- [x] Explicación de por qué se necesita un AI Agent con RAG
- [x] System Prompt completo visible
- [x] Al menos dos puntos de manejo de errores documentados
- [x] Capturas del canvas y de una ejecución exitosa
- [x] El workflow tiene al menos dos entradas, RAG, AI Agent y camino de errores
