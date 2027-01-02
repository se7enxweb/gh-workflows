<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\InfoCollection;

use Netgen\Bundle\EzPlatformSiteApiBundle\View\Builder\ContentViewBuilder;
use Netgen\Bundle\EzPlatformSiteApiBundle\View\ViewRenderer;
use Netgen\EzPlatformSiteApi\API\Values\Content;

/**
 * Renders content in a view type, as the Twig function ng_view_content() does.
 */
final class ContentRenderer
{
    /**
     * @var \Netgen\Bundle\EzPlatformSiteApiBundle\View\Builder\ContentViewBuilder
     */
    private $viewBuilder;

    /**
     * @var \Netgen\Bundle\EzPlatformSiteApiBundle\View\ViewRenderer
     */
    private $viewRenderer;

    public function __construct(ContentViewBuilder $viewBuilder, ViewRenderer $viewRenderer)
    {
        $this->viewBuilder = $viewBuilder;
        $this->viewRenderer = $viewRenderer;
    }

    /**
     * @param array<string, mixed> $parameters
     */
    public function renderContent(Content $content, string $viewType, array $parameters = []): string
    {
        $view = $this->viewBuilder->buildView(
            [
                'content' => $content,
                'location' => $content->mainLocation,
                'viewType' => $viewType,
                'layout' => false,
                '_controller' => 'ng_content::viewAction',
            ] + $parameters
        );

        return $this->viewRenderer->render($view, $parameters, false);
    }
}
