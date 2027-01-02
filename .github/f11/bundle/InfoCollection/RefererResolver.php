<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\InfoCollection;

use eZ\Publish\API\Repository\Exceptions\NotFoundException;
use eZ\Publish\API\Repository\Exceptions\UnauthorizedException;
use eZ\Publish\API\Repository\LocationService;
use eZ\Publish\Core\MVC\Symfony\Routing\UrlAliasRouter;
use Symfony\Component\HttpFoundation\RequestStack;
use Symfony\Component\Routing\Generator\UrlGeneratorInterface;

/**
 * Finds the address of the page that a form was opened from. The form stores it with the entry.
 */
final class RefererResolver
{
    /**
     * @var \Symfony\Component\HttpFoundation\RequestStack
     */
    private $requestStack;

    /**
     * @var \Symfony\Component\Routing\Generator\UrlGeneratorInterface
     */
    private $urlGenerator;

    /**
     * @var \eZ\Publish\API\Repository\LocationService
     */
    private $locationService;

    public function __construct(
        RequestStack $requestStack,
        UrlGeneratorInterface $urlGenerator,
        LocationService $locationService
    ) {
        $this->requestStack = $requestStack;
        $this->urlGenerator = $urlGenerator;
        $this->locationService = $locationService;
    }

    public function getReferer(?int $refererLocationId = null): string
    {
        if ($refererLocationId !== null) {
            try {
                // The router does not check whether the visitor may read the location
                $location = $this->locationService->loadLocation($refererLocationId);

                return $this->urlGenerator->generate(
                    UrlAliasRouter::URL_ALIAS_ROUTE_NAME,
                    ['locationId' => $location->id],
                    UrlGeneratorInterface::ABSOLUTE_URL
                );
            } catch (NotFoundException | UnauthorizedException $e) {
                // The address of the request is used
            }
        }

        $request = $this->requestStack->getCurrentRequest();
        if ($request === null) {
            return '';
        }

        return (string) ($request->headers->get('referer') ?? $request->getPathInfo());
    }
}
