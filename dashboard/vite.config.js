import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// base: './' -> derlenen site hangi alt yolda yayınlanırsa yayınlansın çalışır
// (ör. https://<kullanici>.github.io/<repo>/). Tek sayfalı uygulama, router yok.
export default defineConfig({
  base: './',
  plugins: [react()],
  build: { chunkSizeWarningLimit: 1500 },
})
