import { useCallback, useEffect, useMemo, useState } from 'react'
import { createBrowserRouter, Navigate, RouterProvider } from 'react-router-dom'
import { getHealth } from './api'
import { AppShellContext } from './context/AppShellContext'
import { useAuth } from './context/AuthContext'
import { useDashboardUxState } from './hooks/useDashboardUxState'
import { useHouseholds } from './hooks/useHouseholds'
import { useMembers } from './hooks/useMembers'
import { AppLayout } from './layouts/AppLayout'
import { AuthLayout } from './layouts/AuthLayout'
import { ProtectedOnboardingLayout } from './layouts/ProtectedOnboardingLayout'
import { ErrorBoundary } from './components/ErrorBoundary'
import { ErrorPage } from './pages/ErrorPage'

/** Lazy route: loads the page chunk on first visit (pages use named exports). */
// If the chunk is gone (new deploy while the SPA was open), reload to pick up the new build.
// Guard by time, not by success: a successful load after the reload must not re-arm it.
const page = (load, name) => async () => {
    try {
        return { Component: (await load())[name] }
    } catch (err) {
        const last = Number(sessionStorage.getItem('chunk-reload-at') || 0)
        if (Date.now() - last < 60_000) throw err
        sessionStorage.setItem('chunk-reload-at', String(Date.now()))
        window.location.reload()
        return new Promise(() => {})
    }
}

/**
 * Static router — created once at module level so React never tears down and
 * recreates the router tree on state changes inside AppShell.
 * Shared state is distributed via AppShellContext instead of router-element props.
 */
const router = createBrowserRouter([
    {
        path: '/',
        element: <AppLayout />,
        errorElement: <ErrorPage />,
        children: [
            { index: true, lazy: page(() => import('./pages/DashboardPage'), 'DashboardPage') },
            { path: 'expenses', lazy: page(() => import('./pages/ExpensesPage'), 'ExpensesPage') },
            { path: 'balances', lazy: page(() => import('./pages/BalancesPage'), 'BalancesPage') },
            { path: 'installments', lazy: page(() => import('./pages/InstallmentsPage'), 'InstallmentsPage') },
            { path: 'fixed-expenses', lazy: page(() => import('./pages/FixedExpensesPage'), 'FixedExpensesPage') },
            { path: 'cards', lazy: page(() => import('./pages/CardsPage'), 'CardsPage') },
            { path: 'settings/household', lazy: page(() => import('./pages/OnboardingHouseholdPage'), 'OnboardingHouseholdPage') },
            { path: 'rules', lazy: page(() => import('./pages/RulesPage'), 'RulesPage') },
            { path: 'dashboard', element: <Navigate to="/" replace /> },
            { path: 'movements', element: <Navigate to="/expenses" replace /> },
            { path: 'settings', element: <Navigate to="/rules" replace /> },
            { path: 'onboarding/member', lazy: page(() => import('./pages/OnboardingMemberPage'), 'OnboardingMemberPage') },
            { path: 'members/new', lazy: page(() => import('./pages/OnboardingMemberPage'), 'OnboardingMemberPage') },
        ],
    },
    {
        element: <AuthLayout />,
        errorElement: <ErrorPage />,
        children: [
            { path: '/login', lazy: page(() => import('./pages/LoginPage'), 'LoginPage') },
            { path: '/register', lazy: page(() => import('./pages/RegisterPage'), 'RegisterPage') },
        ],
    },
    {
        element: <ProtectedOnboardingLayout />,
        errorElement: <ErrorPage />,
        children: [
            { path: '/onboarding/household', lazy: page(() => import('./pages/OnboardingHouseholdPage'), 'OnboardingHouseholdPage') },
            { path: '/onboarding/cards', lazy: page(() => import('./pages/OnboardingCardsPage'), 'OnboardingCardsPage') },
            { path: '/onboarding/fixed-expenses', lazy: page(() => import('./pages/OnboardingFixedExpensesPage'), 'OnboardingFixedExpensesPage') },
        ],
    },
    { path: '*', element: <Navigate to="/" replace /> },
])

/**
 * AppShell — holds shared state (households, health) and provides it through
 * AppShellContext so layouts and pages can consume it without prop-drilling.
 */
function AppShell() {
    const { isAuthenticated, handleProtectedError } = useAuth()
    const [health, setHealth] = useState('checking...')

    useEffect(() => {
        let active = true
        getHealth()
            .then((status) => { if (active) setHealth(status === 'ok' ? 'ok' : status) })
            .catch(() => { if (active) setHealth('offline') })
        return () => { active = false }
    }, [])

    const {
        householdId,
        households,
        loadingHouseholds,
        setHouseholdId,
        loadHouseholds,
    } = useHouseholds({ isAuthenticated, handleProtectedError })

    const {
        members,
        loadingMembers,
        loadMembers,
    } = useMembers({ isAuthenticated, householdId, handleProtectedError })

    const {
        currentPeriod,
        periodStatus,
        setPeriodStatus,
        loadPeriod: reloadPeriod,
        selectedPeriodId,
        setSelectedPeriodId,
        isLoadingPeriod,
    } = useDashboardUxState(householdId)

    const selectedHousehold = useMemo(
        () => households.find((h) => h.id === householdId) ?? null,
        [householdId, households],
    )

    const handleReload = useCallback(async () => {
        await Promise.all([
            loadHouseholds(),
            reloadPeriod(),
        ])
    }, [loadHouseholds, reloadPeriod])

    const shellValue = useMemo(() => ({
        health,
        householdId,
        households,
        loadingHouseholds,
        selectedHousehold,
        setHouseholdId,
        loadHouseholds,
        handleReload,
        periodStatus,
        setPeriodStatus,
        currentPeriod,
        reloadPeriod,
        members,
        loadingMembers,
        loadMembers,
        selectedPeriodId,
        setSelectedPeriodId,
        isLoadingPeriod,
    }), [
        health,
        householdId,
        households,
        loadingHouseholds,
        selectedHousehold,
        setHouseholdId,
        loadHouseholds,
        handleReload,
        periodStatus,
        setPeriodStatus,
        currentPeriod,
        reloadPeriod,
        members,
        loadingMembers,
        loadMembers,
        selectedPeriodId,
        setSelectedPeriodId,
        isLoadingPeriod,
    ])

    return (
        <ErrorBoundary>
            <AppShellContext.Provider value={shellValue}>
                <RouterProvider router={router} />
            </AppShellContext.Provider>
        </ErrorBoundary>
    )
}

export default AppShell
