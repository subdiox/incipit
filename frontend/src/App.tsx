import { useEffect } from 'react'
import { Navigate, Route, Routes } from 'react-router-dom'
import { useScrollToTopOnNavigate, useSiteTitle } from '@/lib/hooks'
import { Layout } from '@/components/Layout'
import { RequireAdmin, RequireAuth } from '@/components/RequireAuth'
import { LoginPage } from '@/pages/LoginPage'
import { LibraryPage } from '@/pages/LibraryPage'
import { BookDetailPage } from '@/pages/BookDetailPage'
import { ReaderPage } from '@/pages/ReaderPage'
import { ShelvesPage } from '@/pages/ShelvesPage'
import { HistoryPage } from '@/pages/HistoryPage'
import { CollectionPage } from '@/pages/CollectionPage'
import { RankingsPage } from '@/pages/RankingsPage'
import { RecommendedPage } from '@/pages/RecommendedPage'
import { AdminPage } from '@/pages/AdminPage'
import { AccountPage } from '@/pages/AccountPage'

export function App() {
  const siteTitle = useSiteTitle()
  useEffect(() => {
    document.title = siteTitle
  }, [siteTitle])
  useScrollToTopOnNavigate()

  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />

      {/* Reader is full-screen and lives outside the app shell. */}
      <Route
        path="/books/:id/read"
        element={
          <RequireAuth>
            <ReaderPage />
          </RequireAuth>
        }
      />

      <Route
        element={
          <RequireAuth>
            <Layout />
          </RequireAuth>
        }
      >
        <Route path="/" element={<LibraryPage />} />
        <Route path="/collections/:id" element={<CollectionPage />} />
        <Route path="/rankings" element={<RankingsPage />} />
        <Route path="/rankings/:key" element={<RankingsPage />} />
        <Route path="/recommendations" element={<RecommendedPage />} />
        <Route path="/books/:id" element={<BookDetailPage />} />
        <Route path="/shelves" element={<ShelvesPage />} />
        <Route path="/shelves/:id" element={<ShelvesPage />} />
        <Route path="/history" element={<HistoryPage />} />
        <Route path="/account" element={<AccountPage />} />
        <Route
          path="/admin"
          element={
            <RequireAdmin>
              <AdminPage />
            </RequireAdmin>
          }
        />
      </Route>

      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  )
}
