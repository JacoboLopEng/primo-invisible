# Primo invisible 2026

Web para el primo invisible (presupuesto 20 €). Cada primo se apunta con su nombre y hasta 4 deseos, recibe un código de 6 letras para volver a entrar, y cuando el organizador hace el sorteo ve a quién le ha tocado y su lista. No hace falta cuenta.

## Puesta en marcha (unos 5 minutos)

1. **Supabase**: crea un proyecto gratis en supabase.com.
2. Abre **SQL Editor**, pega `setup.sql`, cambia `CAMBIA-ESTE-PIN` por tu PIN de organizador y pulsa **Run**.
3. En **Project Settings > API** copia la *Project URL* y la clave *anon public*, y pégalas en `window.CONFIG` al principio de `index.html`.
4. **GitHub Pages**: en el repo, Settings > Pages > Deploy from a branch > `main` / root.
5. Pasa el enlace a los primos: `https://<tu-usuario>.github.io/primo-invisible/`

## Organizador

Abre la web con `#admin` al final (`.../primo-invisible/#admin`) y entra con el PIN. Desde ahí:

- **Hacer el sorteo**: una sola cadena aleatoria, nadie se toca a sí mismo. Se puede repetir si alguien se apunta tarde.
- Dar un **código nuevo** a quien pierda el suyo. El organizador nunca ve los códigos ni quién le toca a quién.
- **Quitar** a alguien. Cada primo también puede borrarse a sí mismo desde su ficha.

## Privacidad

Las tablas no se pueden leer directamente: todo pasa por funciones de la base de datos. Cada primo solo ve su emparejamiento con su código. El sorteo es anónimo también para el organizador: solo podría verlo entrando en la base de datos de Supabase.
