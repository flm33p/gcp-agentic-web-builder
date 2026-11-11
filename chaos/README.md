# Chaos Engineering & Load Testing (`/chaos`)

Suite de pruebas de estrés, resiliencia e inyección de fallos implementada con **Locust**.

## Experimentos Soportados
1. **Pico de Tráfico y Aislamiento de Planos**: Simulación de usuarios concurrentes sobre el Plano de Datos para verificar el autoescalado en Cloud Run, el corte por *Rate Limiting* (`HTTP 429`) y la disponibilidad intacta del Plano de Control (Panel Admin).
2. **Apagón de IA Local (Fallback en Vivo)**: Verificación del *Circuit Breaker* conmutando automáticamente desde Ollama local hacia Gemini / Vertex AI sin pérdida de peticiones.
3. **Inyección de Fallo Crítico y Alerta Real**: Disparo controlado de errores (`/api/v1/admin/chaos/trigger-500`) para validar la captura en Cloud Monitoring y la notificación inmediata en **Telegram**.
